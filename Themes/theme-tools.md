# Theme tools: live preview, the remote and the developer view

The working notes for `cozydev-theme watch`, `cozydev-theme remote` and the developer view, the tools for drawing
a theme round after round at the screen, and the studio's commands that stage, measure and show a moment (below).
It is the reference beside each command's `--help`, and it ships with the theme skill as it is: the skill's
`reading.list` names it, and `scripts/bundle.sh` copies it to the bundle's `studio/skill/reading/theme-tools.md`,
which the skill reads as `reading/theme-tools.md`. So it is also read by people without the repository: where it
says `scripts/theme` or a checkout's `build/cozydev.app`, the bundle's `cozydev-theme` and its own app stand in.

## The app holds a file against F1

Every theme file the app is asked to add, by the question a person's add asks or by the remote's `theme add`, is
held against the flash gate (`F1` in the checklist) after the reader has taken it and before it is written: a file that
fails is refused and not written, and nothing of it is drawn. It is not done at launch, not for a file already in the
themes folder and not for one put there by hand. The refusal is one of two sentences, the gate's `it flashes: a part of it
changes N times a second over a large part of the window, which can harm people with photosensitive epilepsy`, or `it is
too large to check for flashing`, after the file's name. The gate counts its work before it does it, first the drawing
(`FlashGate.mostWork`, 2^30) and then the measuring (`FlashGate.mostMeasure`, 2^29), each four times the heaviest of the
five shipped scenes (Lighthouse) rounded up to a power of two; a file past the drawing bound is refused undrawn, within a
tenth of a second, and one past the measuring bound only after its drawing has been done, which can take seconds. A
file just under the bounds can take some seconds on an M1 Pro: in the remote's `theme add` the main thread waits for
it, while a person's add runs the gate off the main thread. The tool's `check` has no
such bound.

What the gate does not see is what F1 does not: blinks through tracks, conditions and scripts, a variant's or scheduled
book's restart at each slot, the engine's own light (the beam, the alarm's pulse, the lightning, blends between palette
stops), and which of the things stand together in one block.

## The developer switch

`COZYDEV_DEV=1` in cozydev's environment turns the developer tools on. Without it (any other value, or unset)
none of them exist: no socket, no file watcher, no menu item and no HUD. Nothing ships with it on.

With it on:

- the app listens for the remote on a Unix-domain socket, `remote.sock` in its state folder
  (`COZYDEV_STATE_DIR`, or `~/Library/Application Support/cozydev`). The folder must be yours and writable by no
  one else (a missing one is made 0700); the file is 0600 and a peer of another user is turned away; there is never
  a TCP port. One socket serves the process, and every command applies to every window; each connection is served
  on its own, so a client that is slow or sends nothing holds up only itself, for at most 2 s. A socket of yours
  left by a cozydev that is gone is replaced; one a running cozydev listens on is left alone, and so is anything at
  the path that is not a socket of yours (a symlink, a file): the app then has no remote, and one line on stderr
  says why;
- when `COZYDEV_THEME=<path>` names the scene file, the app reloads it in place whenever it changes, without
  restarting the app or its terminals. The reload reads the file through the same reader and validation as a
  launch; a doc that fails leaves the last good scene and writes one line to stderr
  (`cozydev: reload: kept the last scene: …`). The man starts his walk again in the new scene. A doc that is
  missing or does not read at launch leaves the windows in plain ink, with one line
  (`cozydev: the scene waits for a good doc at …`), and the first good one brings the scene in;
- `COZYDEV_FIRST_START=1` makes a run with its own state (`COZYDEV_STATE_DIR`) put the first-start questions, as a
  plain launch does; such a run otherwise leaves them out, so a check or a measurement is never stopped by a sheet;
- View > Developer View shows and hides the developer view (no key of its own). `COZYDEV_HUD=1` shows it from
  launch;
- two seams keep a run of Make Your Own Theme… away from the person's own: `COZYDEV_WORK_DIR=<absolute folder>` is
  set up in place of `~/cozydev-themes`, and `COZYDEV_MAKE_THEME_SCRIPT=<absolute path>` is what the tab's first line
  runs in place of the bundle's `make-theme.sh`, so a test never starts Claude Code. Without the switch, or with a
  path that is not absolute, both are ignored. Share Your Theme… has the same two: it uses `COZYDEV_WORK_DIR`, and
  `COZYDEV_SHARE_THEME_SCRIPT=<absolute path>` is what its tab runs in place of `share-theme.sh`.

## The tool's home

`cozydev-theme` runs from one of two homes (`ToolHome`):

- **a checkout**: the tool built in cozydev's repository (`scripts/theme`, `.build/release/cozydev-theme`). Its home
  is the checkout that holds the working folder. `app start` starts the checkout's `build/cozydev.app`, built again
  by `scripts/bundle.sh` when it is older than the app's sources, and the origin's line names the checkout and its
  commit (`engine cozydev @ 16cc7e7`);
- **a bundle**: the tool that ships in `cozydev.app/Contents/MacOS/`, for people without the repository. Its home is
  that bundle, whatever the working folder. `app start` starts the bundle's own app, never stale and never built (a
  bundle with no app says which one is missing, before anything is baked); the tab's player is the bundle's tool; a
  review's checklist is the bundle's skill's (`Contents/Resources/studio/skill/checklist.md`); and the origin's line
  names the bundle and its stamp, not a commit (`engine cozydev @ bundle 0123456789ab`).

A bundle has no repository, so the commands that need one refuse it with exit 1 and say so:
`gates`, `sitting`, `cost --sitting` and `compare` (`gates: needs cozydev's repository; this cozydev-theme runs from
…`).

The bundle's tool also refuses to run inside cozydev's repository, whatever the command: a folder at or above the
working folder that holds `Package.swift`, an executable `scripts/theme` and `Sources/cozydev-theme`. Its engine is
the one the app was built with and the repository's sources may be newer, so it names that checkout's
`scripts/theme`, which builds the repository's own tool. Run the bundle's tool from a folder outside the checkout,
by its absolute path.

### What the bundle carries for the studio

`scripts/bundle.sh` puts the tool and what a person needs to make a theme without the repository into
`cozydev.app/Contents`:

```
MacOS/cozydev-theme                 the tool, built in release
Resources/cozydev_ThemeKit.bundle   cozy.js and page.js, which the tool finds in Contents/Resources
Resources/studio/stamp              64 hex characters and a newline
Resources/studio/skill/             .claude/skills/cozydev-theme, without in-the-repo.md and without dot files
Resources/studio/Themes/<id>/       manifest.json, moments.json and the *.js of each id on Themes/bundled.json
Resources/studio/make-theme.sh      what the Make Your Own Theme tab's first line runs
Resources/studio/share-theme.sh     what the Share Your Theme tab's first line runs: make-theme.sh beside it, told `share`
```

A theme's `reference/` and its baked scene file are not among the sources: the baked files the app shows lie in
`Resources/themes/`, and the bundle's tool baking `studio/Themes/lighthouse` gives that `lighthouse.scene.json` byte for byte
(`scripts/smoke.sh` checks it).

The **stamp** names the studio's contents as one: the SHA-256 of the list `shasum -a 256` gives for
`MacOS/cozydev-theme`, every file under `Resources/cozydev_ThemeKit.bundle` (cozy.js and page.js: a change to cozy.js
alone changes what a bake gives and can leave the tool's bytes the same) and every file under `Resources/studio` but
the stamp, named by their paths inside `Contents`
and in `LC_ALL=C` order. It is written last, before `codesign`, so it is of the tool as built, not as signed. Its first
12 characters are the origin line's `engine cozydev @ bundle <stamp>`.

`make-theme.sh` starts Claude Code with one fixed first message (`Use the cozydev-theme skill. I want to make my own
cozydev theme.`), found on the `PATH`, else at `~/.claude/local/claude`, else at `~/.local/bin/claude`. When there is
none it prints one line that says where to get it and exits 0.

Every tab in the app has `cozydev-theme` as a command, with no setup: Ghostty puts the app's `Contents/MacOS` at the
end of the `PATH` of the shell it starts (seen in a tab on 2026-11-24), so a `cozydev-theme` earlier on the person's
own `PATH` would come first. The person runs it in their own theme folder, outside any checkout of cozydev.

## Live preview

```sh
swift run cozydev-theme watch Themes/lighthouse          # in one terminal
COZYDEV_DEV=1 COZYDEV_THEME=$PWD/Themes/lighthouse/lighthouse.scene.json \
  build/cozydev.app/Contents/MacOS/cozydev        # in another (scripts/bundle.sh first)
```

Start `watch` first, so the scene file is the folder's own when cozydev starts; cozydev started before it waits
in plain ink for the first bake. `watch` bakes the folder at once and again after every save, once the folder has
been quiet for 0.3 s (it looks ten times a second, at every file but dot files and `*.scene.json`). A bake that
fails prints its errors, as `bake` does, and writes nothing, so the scene file stays the last good doc and the
running app keeps showing it. A bake that runs past its time limit (an endless loop in the theme) may leave its
JavaScript running, so `watch` then says so and exits 1: fix the theme and start it again. The app sees a new
scene file within about 0.3 s, so a save shows within about a second.

**The caps a bake stands at.** `bake` and `watch` (and no other command that bakes on the way) print one more line
after their line of bytes, `caps: shapes 15843 of 16384, frames in a flipbook 64 of 64 (wash), colours in a palette
31 of 31 (things), …`: the counted caps of the reader (`SceneDocReader.Caps`) the theme uses 90 % of or more, the
whole scene's caps first (layers, shapes, places, the file: reached, they stop the theme) and then those held by
each container, each group the fullest first, at most six named and then `and <n> more (check lists all)`, with the fullest container's name where
a cap is held by each of many (a flipbook, a palette, a plate). No line when none is near. A theme at a cap is not
refused, but the next frame, colour or shape the theme adds will be: the line is the warning before it.

## The remote

`cozydev-theme remote [--app <name>] <command>` sends one command, to the app named, else the one `COZYDEV_STATE_DIR` names, else the one `app start` started while it runs, else the person's own, and prints the app's one-line reply: `ok` and what it did, or
`error: …`. It exits 0 for `ok`, 1 for an error or when no cozydev listens, and 2 for a command it does not know
(checked before anything is sent). Each command overrides what the world feed or the signals give until `reset`.

The words for the man (`swarm`, `fish`, `commits`, `work`, `welcome`, `yawn`, `typed`, `conjure`, `agents`, `compact`) drive a format-1 theme. A glyph theme answers the signals, `tool`, `weather`, `event`, the clock's words, `number` and `fire`.

| Command | What it does |
|---|---|
| `at <2026-12-13T07:30>` | the scene's day at that moment, local time (seconds and an ISO 8601 zone are taken too); `at 07:30` is that time on the day the scene shows |
| `now` | the day back at the world's own now (or `COZYDEV_SCENE_DATE`'s moment) |
| `speed <x>` | the day x times as fast as real time from the moment it shows (`speed 1800` is a day in 48 s, as solar-clawd's demo); the flipbooks and the man keep their pace, the layers keep their cadences to the day (the sky drawn every 240 ticks of a real day is drawn every tick at 1800), and the terminal's glyph rim follows the scene's day a scene minute at a time |
| `pause`, `play`, `step` | hold the day and the scene's seconds still, let them run on from there, or move both one tick of 1/24 s (the day by a tick times the speed); `step` pauses first |
| `signal asking\|urgent\|done\|off` | the agent's question (urgent is asked 120 s ago, so the alarm shows), done, or no signal |
| `signal asking <seconds>`, `signal done <seconds>` | the same, with the wait begun that many seconds before the scene's day (0 to 3600), so an alarm's script that waits on the wait's age can be staged without the wait; `urgent` and `off` take no seconds |
| `number <name> <value>\|off` | pin a number a glyph theme asks (`activity`, `moonBearing`, `moonElevation`, `moonPhase`, `moonlight`, `waited`, `weekday`, `worked`) at that value until `off` or `reset`; developer switch only. In a moment it is a step's `do: "number moonlight 1"`, and at launch `COZYDEV_SCENE_SIGNALS=worked=<s>` |
| `fire <event>` | fire an event of a glyph theme now: `meteor`, `newDay` or the theme's own (letters, digits, `-` and `_`, at most 64); developer switch only |
| `swarm <x> asking\|urgent\|done` | a swarm of fireflies leaves his cap for a tab whose middle is `x` points from the window's left edge (as `shot --signals beckon=<x>,swarm`), as when a tab that is not selected finishes or asks; he frees his hands and makes the gesture a half second after, if the theme names a script for it. It goes before the word's own `signal` when it weighs more (urgent before asking before done) or, equal, has waited as long or longer, and gives way to a heavier or older one; the weights are fixed when each word is given, since the remote has no clock to turn a wait urgent. It stays until `swarm off` or `reset`. The studio and the app's kept frames draw no fireflies: a moment with the word shows the man's side only |
| `swarm off` | no swarm |
| `fish <0-10>` | the fish on the line, as a new catch at that moment; 0-10 as `shot --signals fish=` |
| `commits <0-24>` | the commits in the day's garden, in place of the day's own count; a count that rose (the first one rises from an empty garden) has its newest commit at that moment, and what it added waits for him: he walks to the theme's `conjure` place and conjures it (the `conjure` row below says when he does not, and it comes up by itself); one that fell or stayed is a garden that only stands there |
| `work <minutes>\|off` | the selected tab's agent has worked that many minutes without a break at that moment (0-1440, a decimal if wanted), and works on; `off` is an agent not at work. His tea break is due 3 minutes into the work and every 10 after, and may start for 2 minutes: `work 3` sends him to his tea at once (in Lighthouse the table on the balcony, where he keeps his mug from the pour until he goes in, and runs in with it when he is asked) if he stands calmly in his day, in everyday motion; while he does not, the break may still start any time in those 2 minutes. A pause begun runs its two minutes whatever `work` says then; the same slot is not taken twice, so send `work 3` again for another |
| `welcome` | the man is asked to welcome you at that moment, as when the day's first window opens or you come back to the Mac after 20 minutes: he waves for 1.5 s; the klump stays under his cap. He waves when he stands calmly in his day, in everyday motion; while he does not, or the scene stands still, the welcome waits 10 s and is then dropped, and asleep it is dropped at once. Send it again for another |
| `yawn` | he yawns at that moment, whatever the hour: 1.5 s with `zz` on his screen, what he holds put away. He stands calmly, in everyday motion, within 10 s; unlike a welcome, one asked for while the scene stands still is dropped at once |
| `typed` | a key in cozydev at that moment. The yawns of a night come by themselves: `at 00:30`, then `typed`, and he yawns about every 5 to 10 minutes of the scene's seconds (the first 6 to 9 minutes after launch) while the last key is under 5 minutes old; `yawn` shows one at once |
| `conjure` | his ten minutes between two conjurings are forgotten at that moment, so the next commits that rise wait for him: `conjure`, `commits 0`, then `commits 12`, and he walks to the theme's `conjure` place (in Lighthouse the jetty's foot, at the islet's rim), throws his arms out for 2 s with a ring of sparks over the garden while the twelve come up, looks at them for 1 s and walks back. This is the one time his klump is seen: it glides up out of his cap as his arms go out, sits on it through the 3 s and glides back in (not in rain or a storm). Without it he sets off at most once in ten minutes, counted from his setting off, and commits that come inside them rise by themselves. He sets off when he stands calmly in his day, in everyday motion; a commit waits 2 minutes for him at most and then comes up by itself, as it does at once in a theme that names no `conjure` place, and wherever everyday motion cannot be counted on to come back (Motion "Stilla", pause, Reduce Motion, Low Power Mode, heat, a saver mode on battery, idleness: anything but the window not being in front). The two minutes and the ten are counted on the scene's day: under `speed` they pass that much faster, and an `at` or `now` that moves the day by more than two minutes stands everything that waits, as a window does that was not drawn that long. `conjure` itself stays at the moment it was asked when the day jumps. `conjure` alone shows nothing: it needs a count that rises |
| `agents <0-7>` | the selected tab's subagents, in place of the hooks' count: each is a small klump. A count that rises sends that many out of his cap, one every 0.3 s, away in hops to the nearest end of a door or a hidden way of the theme (in Lighthouse the lighthouse's door, or the hatch when he is on the gallery; in a theme with neither, out by the nearer side of the scene), and one that falls brings them home the same way and up into the cap; a trip takes at most 3 s. The trips show only while he stands or sits calmly at rest and in sight (`stand`, `look`, `gaze`, `fish`, or `sit` at his tea), in everyday motion: otherwise the count changes with nobody in sight, as it does when you change tabs |
| `compact on\|off` | a compaction begins at that moment, or ends at it. In a theme with a `grill` script he grills from `on`, the embers glow for 3 s after `off`, and then he packs where he stands for 5 s. In a theme that names no compaction (no `grill` script and no `compacting` atom) he packs from `on` until 8 s after `off`. `off` alone is a compaction's end nobody saw begin |
| `tool none\|command\|edit\|read\|web\|other` | the tool the agent is in |
| `weather <code> [wind] [cloudiness] [kp]` | a WMO code, wind in m/s (0-60), cloudiness in percent (0-100) and the Kp index (0-9); what is left out stays the feed's. The weather counts as fresh at the scene's day, so `at` never makes it stale. The reply repeats the four as taken, `-` for the feed's: `ok weather 1 wind 15 cloudiness 20 kp -` |
| `event <kind>\|off` | force an event of that kind, from now and again each time it ends; `off` shows none at all. A kind is cozydev's own (`kite`, `balloon`, `plane`, `comet`, `rainbow`, …) or any name a theme gives its own events: letters, digits, `-` and `_`, at most 64. A kind the scene does not have shows nothing, and a `flag` or `maypole` forced shows nothing in a theme whose events layer leaves it out (its params' `without`, as Lighthouse's does) |
| `event <kind> once` | force it once: it shows from now for its length, and then no event at all, as after `event off` (none of the schedules', no shooting star, rainbow or comet), until `reset` or another `event`; so a `never` after the visit means what it says. `status` says `event=<kind>,once` |
| `event <kind> <slot>` | force it as `event <kind>` does, but in that slot (a whole number, 0 or more) instead of the one its forcings count. Scripts that name one schedule take turns by the slot, and a ride step that names several tracks plays the one the slot picks, so a recipe stages a given round: of two scripts on the schedule, `event ski 5` plays the second (5 mod 2), on round 2 (5 / 2) of its rides. Forced again in the same slot it is the same event, so the script does not start over. It counts as a forcing, so a later `event <kind>` goes on counting. `status` says `event=<kind>,slot:<slot>` |
| `mark <name>` | nothing: the scene, the clock and every override stay as they were. It is a named step for a recipe, so that an expectation's `after` has a step to count from (`after` counts a step's index, never seconds). A name is 1 to 32 letters, digits, `-` and `_`. The reply is `ok mark <name>` with the second it was taken at, as for any word that changes the scene, and the window is refreshed as for one, so the tool's run and the app stay on the same ticks |
| `motion full\|light\|still` | the motion every window applies in place of the policy's (a hidden window still draws nothing) |
| `guard 1pt\|2pt\|auto` | hold the guard's level at a grid for judging looks; the guard goes on judging, and `auto` gives it back its say |
| `hud on\|off` | the developer view |
| `place <latitude>,<longitude>\|off` | the place the sun, the moon and the sky are seen from (latitude -90 to 90, longitude -180 to 180), in place of the feed's; `off` gives the feed's back. It reaches a paused scene too |
| `restart` | the scene made again from the doc it shows (or the file the launch read) and its seconds begun at 0: the man starts over. The count of forced events is zeroed and a forced event forgotten (an `event off` stays); every other override stays. It is no reload and not counted as one |
| `theme <id>` | the same switch as the menu's cozydev > Themes: the bundled theme with that id is read and decoded off the main thread, every window dips to ink, the scene is replaced, and the choice is kept in the state folder's `theme` file. `ok theme <id>` comes when the pick is taken, not when the switch is done; `state`'s `theme` says what is shown. Refused with `error: theme: <why>` while `COZYDEV_THEME` names the doc (as `app start <theme folder>` always does) or when the id is on neither the bundle's list nor the themes folder. A user's own theme (a `.cozytheme` file in the state folder's `themes/`) is picked by its id the same way, and the answer is the same. A theme that does not load leaves the scene as it was, and the app says why on stderr. Not for a recipe |
| `caption <text>\|off` | a line of text over every window's scene, at most 200 characters, until `off` or `reset`. A text with a control or format character in it (an escape, a direction override, a tab) is refused. `stage` writes the staged moment and what it forces there |
| `reset` | every override off, the caption with them; the HUD stays as it is |
| `status` | one line: every override (`-` for the feed's own; `swarm=` the swarm as `<light>@<x>`; `agents=` the subagents; `compact=on\|off`, and none of `typed`, `welcome`, `yawn` and `conjure`, which are moments; the overrides' last word is `place=`), `level=` the level the scene is drawn at, `guards=` the guard's own, `layers=`, `doc=` and `reloads=` |
| `theme add <absolute path>` | judges the file at that path as the app judges an own theme, writes it into the themes folder (`themes/<id>.cozytheme` in the state folder) and switches to it, with no question: this is the one way to add a theme without asking, and it needs the developer switch. The id is the file's `"name"`. It holds the main thread for the one read and for the flash gate, so a file at the reader's size cap costs that stretch and one just under the gate's bounds some seconds more. Answers `ok theme add <id>`, or `error: theme add: <file>: <why>` for a file the reader refuses (`{}` too), a bundled theme's id (the reason names it), a path that is not absolute, or while `COZYDEV_THEME` is set (`COZYDEV_THEME names the theme in this run, so no theme is added`). It holds the file against the flash gate as well (below), and a file that fails it is not written: `error: theme add: <file>: it flashes: a part of it changes 24 times a second over a large part of the window, which can harm people with photosensitive epilepsy`, or `…: it is too large to check for flashing`. Not for a recipe |
| `theme make` | what Themes > Make Your Own Theme… does: the work folder (`~/cozydev-themes`, or `COZYDEV_WORK_DIR`) is set up from the bundle on the app's own queue, off the main thread and one at a time, and a tab is opened there in the front window (or in a new window when none is open) whose first line runs `make-theme.sh` (or `COZYDEV_MAKE_THEME_SCRIPT`). Answers `ok theme make` at once; what came of it is one line on stderr (`cozydev: theme make: made\|renewed\|current <folder>`), and a folder that is refused is `cozydev: theme make: <path> <why>` on stderr and no tab, never a sheet. Not for a recipe |
| `theme share` | what Themes > Share Your Theme… does: the same work folder and tab as `theme make`, running `share-theme.sh` (or `COZYDEV_SHARE_THEME_SCRIPT`), whose first message goes to the skill's `share.md`. Answers `ok theme share` at once; what came of it is on stderr as for `theme make`, with `theme share` as the word. Not for a recipe |
| `config <key>=<value>` | the terminal's config made again with that line after its defaults and given to every open tab (`font-size=16`, `palette=1=#ff00ff`). Answers `ok` or `error: config: <why>`. Developer switch only, and not for a recipe |
| `setting <key> <value>` | one of the settings window's choices written through the app's store as its control writes it, so an open window follows at once. The keys are the window's own: `motion`, `saving`, `tabLook`, `tabRowGlass`, `textColumns`, `sceneGap`, `agentNotifications`, `latitude`, `longitude`, `place`, `city`, `claudeHooksOffer`, `contextMeterOffer`, the Look pane's wells `lookText`, `lookDim`, `lookAccent`, `lookBlue`, `lookDone`, `lookWarning`, `lookError`, `lookPlan`, `lookAccept`, `lookAdded`, `lookRemoved` (a `#rrggbb`, held to the bar against the ink in use as the well holds it, and open tabs take it), its tune `lookSkyDawn`…`lookSkyNight` (0 to 0.5) and `lookShadowDawn`…`lookShadowNight` (0 to 1), and `lookPart`; a number is read for the keys that hold one, yes/no/true/false/1/0 for a switch. In a run with its own state (`COZYDEV_STATE_DIR`) the choice lives for that run only and writes nothing of the person's. Answers `ok setting <key> <value>`; a well answers with the colour taken, and when the gate moved it, what was asked and its ratio: `ok setting lookDim #7b83af (asked #646b96, 3.5:1)`. Not for a recipe |
| `settings <pane>` | the settings window shown on that pane (`scene`, `text`, `look`, `tabs`, `claude`), as cozydev > Settings… shows it. Answers `ok settings <pane> window <number>`, the number a picture of the window is taken by (`screencapture -l`), or `error: settings: …` when the pane is not there. Not for a recipe |
| `state` | the app's state on one line, `ok` and JSON: the scene's seconds and day, the guard's level, the caption, the doc and the reloads, `saving` (`full` or `saver`: a still scene stops after 20 minutes without input in `full`, 5 in `saver`), `refused` (the last reload the app refused: the sha-256 of its bytes and why), `theme` (the id of the theme shown, bundled or the user's own; absent for `COZYDEV_THEME`'s doc, for plain ink and from an app built before it), `own` (`true` when the theme shown is the user's own; the key is left out otherwise), `look` (the Look pane's stored colour and tune keys that are set, as text), and every window as it last drew (its number, size, text edge, motion, and the man's place, pose, what has him and `carries`, the id of what he carries). It changes and redraws nothing. `stage` and `moment save` read it |
| `front` | the app is activated and its lowest-numbered window ordered in front of every other app's. macOS may still keep another app active; `state` says whether the window is seen. On a locked screen it does nothing and answers `error: front: the screen is locked`, and a window still not shown after it answers `error: front: the window is not shown`. Not for a recipe |
| `size <w>x<h> [<window>]` | the window resized so that its scene is that many points (360x200, the window's minimum, to 4096 a side), its top left corner kept: the lowest-numbered window unless one is named. A window in full screen keeps its size: `error: size: the window is full screen`. Not for a recipe |

Times the remote keeps (since when the agent asks, the catch, the garden's newest commit, since when the agent has worked, the last key, a welcome, a yawn and a conjuring asked for, a compaction's start and end, a forced event's start) are on the scene's day and
move with it when `at` or `now` moves it, so a question asked a minute ago is still a minute old at the new moment.

`shot` and `cost` take the same as a word of `--signals`: `commits=5` is the garden's count (0-24), standing as it
is, and `sprout` with it says the newest commit came as the run starts, so the newest mushroom is coming up or
growing in the run's first half second (`--everyday`). `up=0` with them (0-24, at most the commits) says how many of
the commits stood before the run: the rest wait for the man from the run's start, and he walks to the theme's
`conjure` place and conjures them. With Lighthouse by day, `--at 2026-10-26T13:00 --everyday --signals commits=12,up=0,sprout`
has him on his way from his rod at `--time 6`, his arms out with the ring of sparks over the garden at `--time 10.5`
(his gesture begins about 10 s into the run), the twelve coming up at `--time 11`, him looking at them at
`--time 12.5`, and walking back up the jetty at `--time 14`. `work=4` is an agent four minutes into its work as the
run starts, so the man goes to his tea in the run's first seconds (`--everyday`; without it nothing of his own
starts). `welcome` and `yawn` ask for a wave and a yawn as the run starts, so `--time 1` is in the middle of each;
`typed` is a key as the run starts. `agents=7` is seven subagents from the run's start (`--everyday`): the small
klumps leave his cap one every 0.3 s from the first tick, so `--time 1` shows four on their way and by about 5 s
all are away and none is drawn. `home=6` with it is the subagents done 6 s into the run (over 0, at most 3600):
they come home one every 0.3 s from then, so `--time 7` shows them on their way back. `grill` is a compaction from the run's start and `compacted=25` its end 25 s
into the run (over 0, at most 3600), so with both he grills, the embers are out at 28 s and `--time 30` shows him packing; `embers` is
still the end timed to the shot, which shows the embers themselves.

## The developer view

An overlay over every window's scene, laid out once a second from that window's compositor:

- each stacked layer's box from the compositor's plan, outlined in yellow, or dashed teal when the layer is served
  from the compositor's cache, with the layer's number at its corner;
- a panel at the top left: the guard's level (and the guard's own when the remote holds it elsewhere), the last
  second it judged against its 75 ms/s brake with its long frames and its longest frame, and the window's motion;
  the compositor's frames and GPU ms; and a line a layer: its number, name, cadence (`c24` is every 24 ticks, `c-`
  on change only), `2pt` when it is on the coarse grid, its redraws in the last second, the mean GPU ms of its
  pass, and its state: `stacked`, `cached`, `blank` (its last draw drew nothing, so the compositor skips it) or
  `unseen` (not drawn since the plan was invalidated), with its box.

The guard is an emergency brake: it steps down only when a second goes over 75 ms/s two seconds in a row, and
frames over 2 ms are only counted, never a reason to step down. Themes are still held to the design's 50 ms/s and
2 ms a frame (the frame's own passes, not its span), by `cozydev-theme cost`.

The GPU ms come from timestamps sampled at the start and end of each pass, only while the view is on; a pass that
drew nothing has no time. The view is drawn by Core Animation as part of the window, outside the scene's command
buffers, so the guard never counts it; the timestamps themselves may add a little to the frames' measured time
while it is on. A launch with `COZYDEV_SHOT` never shows it unless `COZYDEV_HUD=1` asks (then `hud on` and the
menu item work too; otherwise the menu item is disabled), and `cozydev-theme shot` draws the scene offscreen and
never has it.

## Reference frames

A theme's look is locked by a few moments drawn by the offline shot path and kept in its folder (ruling R42):
`reference/moments.json` names them, and `reference/<name>.png` holds each as recorded. Lighthouse's are day, dusk with
Claude asking, night with the work done, the storm, the storm's rain alone (`storm-rain`), rain by day (`rain-day`),
the surf, two gusts, two moments of the fishing and his tea on the balcony (`tea`: `--everyday --signals work=4
--time 20`), in a 960 × 600 pt window. The three with rain carry
`--text-right 720`, where the text ends in a window that wide, since rain falls only right of the text.

`shot` and `sheet` without `--text-right` draw a window with no text strip: nothing fades under the text (a train
that fades there is drawn opaque, as the sheet's `71-train-90` was) and the rain falls over the whole window. Give
`--text-right 720` (1010 at `--size full`) to see what the app shows beside its text. A moment says the same with
`"textRight": "none"`; one that says nothing has 720 at 960 × 600. `sheet`'s `contact.png` lays every frame six
across with its name under it, so a frame is found by its name before its own PNG is opened.

```sh
cozydev-theme reference Themes/lighthouse                 # judge every moment against its reference
cozydev-theme reference Themes/lighthouse --out /tmp/ref  # and leave the render and a heat map of what drifted
cozydev-theme reference Themes/lighthouse --record        # draw them again and keep them, on purpose; says which changed
```

`moments.json` is `{"moments": [{"name": "day", "flags": ["--at", "2026-10-26T13:00"]}, …]}`: up to 32 moments,
named by lower-case letters, digits, `-` and `_`, each with the flags `cozydev-theme shot` takes except `--text`.
A moment may add `"layers": ["weather"]`, the doc's layers by name, to draw only those over the ink: a small or
faint part is then judged alone rather than diluted by the whole frame (Lighthouse's `storm-rain`, below). It may add
`"region"`, a rectangle `{"fromRight", "up", "width", "height"}` or a box `{"x", "y", "width", "height"}` of the window
as a watch takes them: only that part of the reference and of the render is judged, so a change the whole frame's
mean swallows (the rain's splashes on the roofs) is seen. A region that follows a thing (`"man"`, an item, a place)
is refused, and a box that does not lie wholly inside the frame is refused with the frame's size. A moment without
a region is judged whole, as before; the heat map `--out` leaves is of the judged part.

A reference's pixels are scene pixels: one PNG pixel a point of the window, the layers laid over the ink #0e1430,
opaque sRGB. A 960 × 600 pt window's reference is a 960 × 600 PNG, about 180 KB for Lighthouse (11 KB for the rain alone).
`cozydev-theme shot` of the same moment is 1920 × 1200 px, each scene pixel magnified to a 2 × 2 block as a Retina
screen shows it, so the reference holds all the shot shows at a quarter of its pixels. A reference is read only when
it is a regular file of at most 4 MB whose header gives at most 4096 pixels a side, before its pixels are allocated,
since a theme folder may come from anyone. Recording draws every moment before it writes any, so a moment that
fails leaves the set as it was. The scene file drawn is the folder's baked one as committed: bake after changing
the sources, then judge. The check exits 1 when a moment drifted or has no reference, and
`ReferenceTests.lighthouseLooksAsRecorded` runs it in `swift test`, so a change to the engine or to Lighthouse's doc that changes
how Lighthouse looks fails until the references are recorded again. Record only for a change that is meant, and look at
the new PNGs before committing them.

**The measure** (`Perceptual.compare` in SceneEngine). Both images are blurred by a 3 × 3 binomial kernel in linear
light, taken to CIELAB (D65), and compared by CIE76 ΔE a pixel. The blur is the eye's: a scene pixel is two device
pixels on a Retina display, about 1.5 minutes of arc at 50 cm, the eye's acuity, so what lies within a pixel or so
is merged as the eye merges it. Two numbers come out: the mean ΔE over the frame, which catches a colour that
drifts everywhere, and the mean ΔE of the worst 12 × 12-pixel tile, about the man's size, which catches a part
that moved or went missing. Exact byte digests were dropped for this because another GPU's rounding changes bytes
without changing the look.

**The tolerance** (`PerceptualTolerance.standard`): the mean at most 1.0 (about the least difference the eye sees
between two flat colours side by side) and the worst tile at most 2.5. It was chosen from these measurements on
Lighthouse's renders, at 70fae22 on an M1 Pro (mean / worst tile):

| Change | Day | Night, done | Storm |
|---|---|---|---|
| Every channel off by one level at random (two in three), and 1 pixel in 100 taking a neighbour's value | 0.28 / 1.73 | 0.31 / 0.90 | 0.29 / 1.07 |
| The same with 1 pixel in 200 | 0.27 / 1.41 | | |
| The man one pixel aside | 0.01 / 10.2 | | |
| The man two pixels aside | 0.01 / 19.5 | | |
| The front plates (the gallery's rail, the hammock, the binoculars, the fishing lantern) left out | 0.01 / 5.1 | 0.01 / 10.9 | |
| The props (his rod and its swing, the fish, the whitecaps, the glint) left out | 0.07 / 48 | | |
| The rain left out | | | 0.01 / 2.0 |
| The rain left out of `storm-rain`, the weather layer alone | | | 0.07 / 7.8 |

The first two rows stand for another GPU: rounding everywhere and, much more than Apple's GPUs are likely to
differ by, a dot's rim or a star falling the other side of a threshold. They stay under half the tile's
tolerance; the smallest part we lock, the front plates by day, is twice over it. In the whole storm frame the rain
is a blind spot: its faint streaks weigh about as much as the rounding, so a lost rain passes there. The moment
`storm-rain` draws the weather layer alone over the ink, where the same loss gives a worst tile of 7.8, three times
the tolerance, so the rain is locked there. The tile was chosen
between 8 (where a hundredth of the pixels flipped already reaches 3.2) and 16 (where the man one pixel aside
counts half), and the blur between 3 × 3 and 5 × 5, which separated the two sides no better.

The same measure judges `DocSceneTests.screensAwayFromHalfAreAsBefore`, whose strip
`Tests/SceneEngineTests/References/screens-before-the-seam.png` holds the screens as they were before the seam was
mended: 24 flat boards of 160 × 100 over white, eight levels at pitch 3, 6 and 10. A flat screen has no sprites and
no motion, so the strip has its own, tighter tolerance, mean 0.5 and worst tile 1.0, chosen on these boards:

| Change | Mean / worst tile, at most or at least |
|---|---|
| The shader's round dots worked out again on the CPU (`cpuBoard`), another float implementation | at most 0.0004 / 0.023 |
| Every channel off by one level at random (two in three) | at most 0.40 / 0.52 |
| The dots squared up at the same level, which the seam's mending does only near half (ruling R32a) | at least 1.0 / 2.69 |
| 1 pixel in 100 taking a neighbour's value | up to 0.96 / 7.2, and it fails |

So the strip holds the dots' shape, not only their coverage and phase: `theSeamStripTellsSquaredDots` checks that
the CPU's round dots pass and its squared ones fail at levels 0.3 and 0.44. A hundredth of the pixels flipped fails
on these high-contrast dots; that much would show at 1x, and the CPU's agreement with the GPU says rounding comes
nowhere near it. `COZYDEV_RECORD_REFERENCES=1 swift test --filter screensAwayFromHalfAreAsBefore` records the strip
again from the current shader and then fails, so a recording is never a green run. Re-recording redefines the
baseline: the strip then shows whatever drew it, no longer the screens before the seam, so do it only for a change
to what the strip is meant to hold.

### The glyph run cache

A glyph theme is baked by running its source in the sandbox, once a form and density, and `check`'s `pure` runs its
ticks as runs of their own. The tool keeps each run by its whole input and fetches it the next time instead of running
it again (`GlyphRunCache`, bound only by `Sources/cozydev-theme`; ThemeKit alone keeps nothing, and a theme of format 1
is never kept). A fetched run gives the same scene file and map, byte for byte, as a run made anew.

- **The key** is SHA-256 over every script's name and bytes in the order the bake hands them over, the call, its
  argument and what else it is given, every field of the sandbox's budget, the SHA-256 of the tool's own executable,
  the macOS build (`kern.osversion`) and the machine (`hw.machine`), each part with its length before it. A tool
  whose own bytes cannot be read keeps nothing and says so.
- **Where:** `~/Library/Caches/cozydev-theme/runs/<first two hex>/<key>`, or the folder `COZYDEV_THEME_CACHE` names;
  `COZYDEV_THEME_CACHE=off` keeps none. Each entry is LZFSE-packed with its SHA-256; one that does not read back whole
  is a miss, is removed and the run is made again. A run that throws is not kept, but one that asks for characters
  (`COZY_WANTS_CHARS`), which is kept as the ask.
- **The cap** is 4 GiB for a tool built from cozydev's repository and 1 GiB for the tool inside an app bundle; over it,
  the entries read least recently go first. `cache` says how full it is and `cache clear` empties it (below).
- **`--fresh`** on any command that bakes a glyph theme (`bake`, `check`, `app start`, `jobs`, `look`, `clip`, `what`,
  `shot`, `moments`, `events`, `stage`; `measure` and `diff` take it and ignore it) makes every run anew, fetches
  none, and keeps them again: for a bake whose time is measured, and one held byte for byte against a file the cache
  did not make.
- **The origin line** ends with what the runs did, `runs: 7, from the cache 7, run 0 (3 s)` (the command's seconds),
  and says `wrote <file> from the run cache` for a scene file a bake wrote now whose every run was fetched. With
  `--json` the line is the origin's `glyph`.
- **One process a run:** a command that needs a run another process is making waits for it and says so on stderr,
  `waiting for process <pid> (<form> <density>), which bakes this run`. With `--no-wait` it does not wait: it says
  `being baked by process <pid> (<form> <density>); try again when it is done` and exits 3. The MCP face gives every call `--no-wait`.

### Progress in Rex

`bake`, `check`, `app start` and `gates` tell the Rex terminal how far they have come, as OSC 7501 on stderr
(`state=working:app=cozydev-theme:progress=<N>`, then `done` or `error`), only when `REX_BLOCK` is set and stderr is
a terminal: in cozydev's own terminal a 7501 `working` would read as an agent working, so nothing is written there or
into a pipe. A glyph bake counts its runs against the runs the last command of the same kind made of the same folder,
remembered in `counts` beside the cache's folder; without one it counts against the runs known so far. N never goes
back and stays at 99 at most until the end.

## The studio's commands

The commands that see a theme the way the skill's `eyes.md` orders it. Each is a public function in ThemeKit
(`Studio.<command>`) that the executable and the MCP face both call; each takes `--json` for its output as JSON,
exits 0 when it did its work, 1 when it found what it looks for (a `fail`, an expectation that does not hold) or
could not work, and 2 for a usage mistake, and writes its pictures into the `--out` folder it is given and says
where. Run them through `scripts/theme`, which builds the tool first when a source is newer. A theme folder is baked
first, as `check` bakes it; a scene file is read as it is, and its theme is its folder.

**Usage, per command.** A command used wrongly (an unknown flag, a missing argument or value) writes the reason on stderr,
first, then its own usage lines and no other command's; `cozydev-theme help <command>` writes those lines on stdout
(exit 0) and `help` alone writes every command's. The lines live in one place, `Usage.commands` in
`Sources/ThemeKit/Usage.swift`: a new flag is written there, under its command (a command of two words, `app start`,
`cost --sitting`, `moment save`, `value keep`, is under its first). A command that takes `--json` looks for it among its
arguments before it parses anything else, so a refusal is JSON too: stdout then holds one object, `{"error": "<the
message>", "exit": <code>}`, and nothing else (the origin line is part of an answer, never of a refusal), with the exit
the run has in text. Stderr has the message and the usage as before, so the MCP face still reads its reason from the
first line.

**The origin line.** Every command that reads a theme (`moments`, `events`, `check`, `look`, `clip`, `measure`, `what`, `diff`,
`review`, `page`, `stage`, `app start`, `moment save`) prints first whose engine drew and what its bake did:
`engine studio-fix-pass @ 9023617 (with changes); baked Themes/lighthouse/lighthouse.scene.json`, or `…; the bake was already the
sources'` when the bake wrote the bytes that lay there, or `…; a scene file given, nothing baked`. A command that
reads several scenes (`diff`, `page`, `review --against`) names each. The engine is the checkout the running tool
was built in, never the working directory: a tool run through MCP, or from another folder, names the checkout whose
build it is. Its commit is `git rev-parse --short HEAD` there, `(not in git)` outside git, and `(with changes)` when
a tracked file of the checkout differs from it, or `Sources` holds a new file not yet added; an untracked file elsewhere does not count. With `--json` the line is not printed: the object has it as `"origin"` (`checkout`,
`commit`, `changed`, `scenes`, `baked`, `line`); `moments` without `--lint`, whose JSON is a list, keeps its list.
`check --out` writes the line too, since it writes what was printed.

**Values.** A theme declares a value at one call, `cozy.value("rock.w", 12)`: the default in a plain bake, the given
value in a variant's. A value is a number, a text or `true`/`false`; its name is letters, digits, `-`, `_` and `.`, at
most 64. `look`, `clip`, `measure`, `what`, `review`, `check`, `moments` and `events` take `--value <name>=<value>`
(repeatable), `diff` takes
`--value-a` and `--value-b`, and the MCP tools a `values` object (`valuesA`, `valuesB` for `diff`). The theme is
still the folder, so its moments and references are found; the variant is baked into a folder under the system's
temporary directory, named by a digest of the theme's path and the values, never into the theme. A value nothing
reads, one name with two defaults, and a value of another sort than its default stop the bake; values with a scene
file are refused. `bake <theme> --value … --out <file>` writes a variant's scene file outside the theme; `values
<theme> [--json]` lists the declared names, defaults and rows; `value keep <theme> <name>=<value>` bakes the value as
a variant, then rewrites the one call's default in the source and bakes the folder, giving the source back its old
text if that bake fails. It refuses a default that is not a literal and a name that does not stand exactly once.

**The source map.** Every bake writes `<name>.scene.map.json` beside the scene file (git-ignored): for each thing
(`plate:rock`, `flipbook:fish2`, `layer:land`, `path:3`, `track:drift`, `place:…`, `schedule:…`, `script:…`,
`palette:…`) its chain of `file:line` rows inside the theme's sources, innermost first, read from the sandbox's own
stack; each plate shape's chain; and the declared values with theirs. A row is "at or above": a thing made in a
helper carries its callers. `t.arc` has no row of its own (it makes keys; its path's row is at `t.path`), and a
flipbook's frame shapes have none. A map whose digest is not the scene file's is refused ("bake again"), a row is
kept only when its file is one of the manifest's sources and its line within it, and a source changed since the bake
is said. A name is printed only when plain; a file that is not is `source <n>`. `watch` does not see the map.

### The moments file

A theme's `moments.json` holds its recipes: `{"moments": [{"name": "tea-break", …}, …]}`, at most 128 moments and
512 kB. A name is lower-case letters, digits, `-` and `_`, at most 64, and is not one the theme's references or the
contact sheet already use (those are moments too, for the tool only). A moment's keys, all but `name` optional:

| Key | What it is |
|---|---|
| `about` | one line on what the moment is for |
| `at` | the scene's day at second 0, `2026-10-26T13:00`, always read in Europe/Stockholm |
| `weather` | the words after the remote's `weather`, `"95 14 95"`; clear `"0 3 30"` when left out |
| `place` | `"59.33,18.07"`; Stockholm when left out. The day, the weather and the place are always pinned |
| `speed`, `motion` | the day's speed, and `full`, `light` or `still` |
| `sizes`, `textRight` | the windows it is judged at (`"960x600"`, `"full"`), and where the text ends: points, or `"none"` for a window with no text strip (as `shot` without `--text-right`); without it 720 at 960 × 600 and 1010 at full |
| `start` | `{"place": "tea", "pose": "sit", "facingRight": true, "tenths": 10, "yields": ["wet"]}`: stands him there as the run begins. `tenths` (0 to 10) lays the context's tenths out from the first frame, as `shot --signals fish=<n>` does: `laid:<n>` holds at once and the tenth's script (a catch, or a trip a tenth) does not run, so a moment of ten things on the deck costs no walk; a step's `fish` takes over from it. `yields` (at most 4 atoms of the format's conditions, as a routine entry's `when` has them, e.g. `["wet"]`) keeps him there only while none of them holds: the theme's own routine follows the staged start, so a step's `weather` rain takes him to the routine's wet place once the start has kept him its 10 s, as it would unstaged; without it he stays put whatever the steps do. `carry` (one of the theme's carried things, `t.carried`) has him hold it from the second tick: `pose` is then the pose it is held in (`hold` in his arms, `lead` led beside him), and the start adds a script `staged` of one step at the place with the thing in his hands, which the staged key starts once he stands there, so a question asked later finds him carrying it and has him set it down as a theme's script would; a thing the theme does not carry, or another pose, is a lint problem. Only the tool can do it; its pictures say they are staged, and `stage` refuses the moment |
| `steps` | at most 32, each `{"at": <s>, "do": "<a remote word>"}` or `{"when": ["by:tea", "pose:sit"], "within": <s>, "wait": <s>, "do": …}`. A step waits for its atoms (the format's conditions, `pose:<pose>`, `event:<kind>`, `carries:<thing>`, and in the tool the five that see, below) at most `within` seconds after the step before (60 by default) and otherwise gives up, which every command says. Its word goes on the tick after the atoms held, or with `wait` (only with `when`, over 0 and at most 60) that many seconds after that, whether they still hold then or not, in the tool and in `stage` alike; an `after` counts from when the word went. No step is applied at tick 0, and a word that would let the world go (`now`, `place off`) is refused. `at:<place>` is false while one of cozydev's own scripts has him (tea, welcome, packing, conjuring, yawn): ask `by:<place>` with a pose |
| `watch` | `{"from": 0, "to": 16, "regions": ["man", {"item": "rock"}, {"place": "tea", "margin": 40}, {"fromRight": 300, "up": 120, "width": 200, "height": 100}]}`: the seconds and the parts `look` and `clip` show |
| `watches` | in place of `watch`, at most 6 in rising order without overlap, so an activity is shown whole (the crest, the slope, the bottom); every reader that takes one watch takes the last, and `review` writes a sheet for each |
| `siblings` | names of the theme's moments that show the same activity in another light or weather; `review` adds each one's whole frame |
| `expect` | at most 16, each exactly one of `{"at": <s>, "holds": [atoms]}`, `{"by": <s>, "holds": …}`, `{"after": <step>, "within": <s>, "holds": …}` and `{"never": true, "holds": …}`. `at` is judged on one sample, the first at or after its second (0 to 600): in the tool the tick ⌈24 · s⌉, the one `look --time` lands on, and in the app the first poll after it; with no sample within two polls (or a tick) of it, it does not hold. `by` holds when the atoms held on some sample up to and including its second, so a `by` that held on the run's first frame says nothing about its second: `check` names each such `by` over 0 in one note. Write `at` for what should stand at a second (a car on a track, a lamp lit), `by` for something he gets to by then. `check` holds the theme's moments to them, and `stage` holds the app to them. Beside the state's atoms, which include `aloft:<n>` (n a whole number 0 to 99, holding while exactly n things an alarm's script let go are in the air, of every item together; the app and the tool both read it, and an app built before it holds none), five see things in what was drawn: `shown:<item>`, `over:<front>:<behind>`, `clear:<a>:<b>` (false when either is not drawn), `meets:<a>:<b>` (a pixel of one within one of the other's; a place is its point), `rests:<a>` (the row under its lowest pixels holds another thing's) and `rests:<a>:<b>` (in that row b is the thing drawn in front under one of them, so what is drawn behind what a stands on does not count; neither side a place); a side is `man`, `down` (the thing he set down, as the engine draws it standing on the ground: `rests:down`, `rests:down:<item>`, `clear:man:down`, `over:man:down`; refused by the lint in a theme with an item called `down`), an item id or `@<place>`. They are judged only in the tool, which draws the moment for them: `stage` says each is "not judged in the app" and does not count it, and a step's `when` may use one only in the tool: it is asked on each tick's frame (only once its state atoms hold) until it holds, so the run draws for it even when no expectation sees, and `stage` refuses such a moment before it sends a word ("<moment>: step <i> waits on <atom>, which only the tool's run can see; stage cannot play it"), as it refuses a `start`. `carries:<thing>` (and `not-carries:`) holds while the director draws that one of the theme's carried things (`t.carried`) in his hands; the app's `state` names it too, so `stage` judges it, and a name the theme does not carry is a lint problem. `down:<thing>` (and `not-down:`) holds while that thing stands on the ground where the alarm had him set it down (`DirectorOutput.down`), from when it leaves his hands until it is in them again; it never holds with `carries:` of the same thing, the app's `state` names it too, and a name the theme does not carry is a lint problem |
| `agent` | at most 64 steps in rising `at`, each `{"at": <s>, "hook": "<event>"}`, `{"at": <s>, "context": <percent>}` or `{"at": <s>, "report": "state=blocked:kind=question:app=claude-code"}` (printable ASCII, at most 200), a hook with an optional `tool`. The moment is played as an agent, on the wall clock, by the player in the app's tab (`player`), which feeds the app's own hook helper and the tab's OSC 7501 reports. Hooks alone never make a tab wait: the app's waiting and the alarm come only from a report, so write one for them. No `at`, `weather` or `place` pin applies (the day is the wall clock's) and no sight atom can be asked. Only `stage` plays it, in an app started with `app start`: the tool refuses to draw it (`look`, `clip`, `measure`, `diff`, `what`, `review`), `check` leaves it to the app and `--compare` is refused. It runs up to 900 s with the display held awake |
| `hours` | `"08-22"`, the Stockholm hours an agent's moment may be staged in (to 24 allowed, wrapping past midnight allowed): the man sleeps at night, so `stage` refuses outside them and says the time |
| `reads` | at most 8 lines of what it should read as, for the person and a reviewer |
| `sets` | the sets it belongs to, such as Lighthouse's `tour`, for `review --set` |
| `pending` | why the moment waits and which task rewrites it, 1 to 200 printable characters. The whole `check` and `moments --lint` list it apart (`waits: <name>: <why>`) and neither lint nor run it, so it is not counted red; asked for by name (`check --moment`, `look`, `clip`, `page`, `review`) it is run and drawn as any other and says that it waits. `ShippedThemesTests` refuses one in `Themes/`, so nothing is merged with it |

`moments --lint` says what is wrong with each, and no command runs a recipe it refuses.

### `moments <theme folder> [--lint] [--value <name>=<value>]… [--json]`

Every moment a name can mean for the theme, one line each: its own, then its references', then the contact sheet's,
with where it comes from and its `about`. With `--lint`, a line a problem in the theme's own (`<name>: <problem>`)
and exit 1, or `moments: <n> hold their form`, then `waits: <name>: <why>` for each that waits, which is not linted. With `--value`, the variant is linted, so a moment that forces an
event only the variant has is not refused. It draws nothing.

### `events <theme or scene> --at <2026-10-26T13:00> [--days <n>] [--value <name>=<value>]… [--json]`

When the theme's own schedules show, from `--at` (Stockholm time, as a moment's `at`) for `--days` days (1 by
default, at most 14): a line a showing, `train  2026-10-26T13:21:15 to 13:22:54  windBelow 14, elevationAbove -6  sun
14.8° at Stockholm`. Its start and end are the first and the last whole second it is up, so a moment whose `at` is the
listed start shows it from second 0; then what the schedule needs of the sky, in the format's words; then the sun's
height at Stockholm, the moments' place unless one names another, as it starts, written with two decimals. The
showings are found under an invented sky that holds the schedule's conditions, since the weather cannot be known (wind
is the weather's, and stays as what the showing needs); the sun's part of the conditions (`sun`, `elevationAbove`,
`elevationBelow`) is asked of the engine with the real sun at Stockholm, `SkyEvents.active` at the showing's start and
along it. The engine's slot, so a showing's start, does not depend on the sun: it returns the showing at every moment the
sun holds the conditions, with its age. So a showing that begins with the sun holding them comes; one whose sun comes
to hold partway is listed as coming from that second (`joins at 06:15:40 when the sun passes elevationAbove -6, its
script from its middle`: the Director starts its script at `t - age`, so it runs from the middle); one the sun leaves
while it shows ends there (`leaves elevationAbove -6 at 16:49:12`, the clock time at which the engine drops it, also
the line's end). Only a showing whose sun holds at no moment of it stands apart under `<kind>, not under this sun:`,
with why (`the sun is at −7.50°, under elevationAbove -6`). In `--json` the lines are in time order and each has `comes`,
`sun` (two decimals, at the line's start), `reason` when it does not come, `joins` (the clock time) when it joins late
and `crosses` (the clock time) when it leaves. The
times are the engine's own: each schedule is asked alone, `SkyEvents.active` at steps of half its event's length, and
its month is the day's, so a schedule of `months` lists only those; no showing is listed twice. A
schedule no sky can hold says `never`; one with no showing in the days says `none`. The engine's own schedules
(`balloon`, `plane`, …) are not listed. It draws nothing. A glyph theme's `events` lists its own
`g.event` times over `--hours` from `--at` in one `--form`, each with the scene second it comes at; that one is the MCP
tool `events`.

### `check <theme or scene> [--moment <name>[,<name>…] [--moments <file>]] [--value <name>=<value>]… [--out <file>] [--json]`

The rules a theme passes before review, one line a finding (`FAIL`, `WARN` or `INFO`, the rule, what it saw), then
`clean` when none is a fail or a warn; exit 1 on a fail. A theme folder's own moments are run and held to their
`expect` under the rule `moments`. A fallen expectation of several atoms names the ones that did not hold on the
sample that decided it (`lit did not hold at the deadline (5 s); at 5 s he was rod, stand`: it may have held earlier, only not with the rest), and where he was. `--moment` runs only
the theme's own moments named, and no other rule: a note says so and how many moments were passed over; a name that
is not one of the theme's own is refused. A scene file is judged as it lies: nothing is baked and nothing is written
beside it, so a file in a folder that cannot be written in, or one taken out of git, is checked as it is; with
`--moment` its moments are its folder's, or those of `--moments <file>` (a moments file as `diff` reads it, which a
theme folder may be given too), and the budget is read from the file's own books. A moment that waits (`pending`) is a note, `waits: <name>: <why>`, and is
run only when `--moment` names it; its lines then say `<name>, which waits: …`. `--value` checks the variant. `--out` writes exactly what was printed to
the file as well. An M2 finding gives how many pixels fade and the box around them in the window's pixels
(`64 pixels faded by alpha away from a shape's edge, in x 611 y 211, 8 × 8`): read that box with `look --zoom` or
`pixels --grid`.

The `budget` note lists every counted cap of the reader, each as `<name> <used> of <cap>`, with the fullest
container's name in brackets where a cap is held by each of many (`frames in a flipbook 64 of 64 (wash)`), and ends
with the three largest flipbooks by the bytes they take in the scene file (`largest flipbooks in the file: wash 98211
bytes, …`). `bake` and `watch` print only the caps at 90 % or more; this is the whole list.

`--json` gives one object, `{"origin": …, "findings": [{"rule", "severity", "detail"}, …]}`. A glyph theme folder is
baked whole in memory and takes `--forms strip|screen|all`, `--densities all|1,1.5` and `--rules <rule>[,<rule>…]`:
without it every rule runs; with it `schema`, `budget` and `layers` always run and the others (`pure`, `G1`, `F1`,
`A1` to `A5`, `R1`, `R-strip`, `moments`) only when named, and a note names those passed over. The bake is the same whatever the rules, so `--rules` saves the
judging and not the bake; fewer forms or densities save both.

### `measure <theme or scene> --moment <name> [--size …] [--pops] [--pixels <layer>]… [--drift] [--sizes] [--contact] [--from <s> --to <s>] [--findings]`

The moment run and measured, as a table (`--findings` gives only the findings, with the moment's name and whether it holds; with `--json`, `{ "ok", "findings" }`, and it is the first thing to ask, since a report is long). The report's `steps` (in `--json`) has a row a step of the moment's recipe: its `word`, and the `tick` and `seconds` it was applied on, none for a step that gave up or was not reached. The table: his route (places with their arrival and departure, the ones he passed,
hidden stretches, the largest step), each layer's rate of redraws, the steps of each moving item and of the clouds,
and the jumps. `--pops` adds what changes over much of the frame at once, and a line `light steps (no threshold yet)`: the three largest changes in mean light (Rec. 709 luma, 0 to 1) in any cell of 12 × 12 points from one tick to the next, the largest cell of each tick, with its second and cell (`x,y w×h` in the window's points; `lightSteps` in `--json`). It reads the frames the pops read, within `--from`/`--to`, and is no finding: no severity, not in `--findings`, and `ok` is unchanged. `--pixels` a layer's repeats (redrawn with
no pixel changed) and its light's steps, `--drift` each layer's colour in a fast day against the day's own pace, and
`--sizes` whether items keep their distances when the window grows to full screen, and `--contact` the contact
table: who covers him or whom he covers and for how long, every item a run shows or hides and whether in the open
(`item-pop`), and him at a still stop, an item just shown or a thing he set down (`down:<thing>`, judged on the first tick it is drawn standing down) with nothing under it (`unsupported`). A showing is
judged on the frame's pixels: of the item's own pixels (its mask on the tick it is first drawn, the tick before's
mask when it stops) it takes those not under things in front (`visible`, of `pixels`), since a covered pixel cannot
change in the frame, and counts those whose colour in the finished frame differs from the tick before (`changed`,
`share` of `visible`), and the largest change in luma among them (`lightStep`, 0 to 1). A showing in the open is an
`item-pop` only over the floor, a share of more than 0.69 of its visible pixels changed
(`ContactMeasures.handoverFloor`, set on Lagoon's hand-overs and the known true pops, not guessed); at or under it
the showing stays in the list as a `handover`, with its numbers, and gives no note. The note says the changed
and visible pixels, the share and the light step. Whether it is in the open is judged on the whole mask as before. Only `stand` and
`sit` are judged: him still at a place in any other pose (a lantern held up, a rod cast) is a `rests` row `not judged:
pose <pose>`, once a pose, never a `none`; at most ten of a
kind, the most pixels first, and it draws every tick, so it is slow (Mountain Hut's `run` 24 s against 5 s). `--from`
and `--to` (seconds, both or neither, inside the run) bound the frames that `--pops`, `--pixels` and `--contact` read:
the ticks before `--from` are drawn and not read, those after `--to` run and not read, and the table's first line says
`frames read from … s to … s`; a pop is then over 8 times the span's median. The route, the layers' rates and the runs stay the whole moment's, and `--drift` and
`--sizes`, which read no frame of the run, are not bounded. A long moment's pops cost the span's frames only:
Sea Railway's `round-b` (511 s) takes 72 s with `--pops`, 6 s with `--pops --from 100 --to 120` and 2 s without. The
table
always has a `runs` section: him first, then up to ten items whose drawing changes, the most interesting first, each
as runs of drawings (`ski/3 × 4, ski/4 × 2, …`), the longest hold, changes a second, returns (a drawing back after
one held under six ticks) and the period; `short-watch` notes a subject whose period is longer than the watch. A finding is a `note` until it
has a floor; it is a `fail` where it breaks the format's rules (he moves at most a pixel a tick as drawn, or 12 pt a
tick on a way, and his drawn row 6 a tick while he is in the air on a ride), drifts by more than ΔE 1, or shifts with the window, and a fail exits 1. Three fails are about ways in and out:
`klump-alone` (his klump in sight while he is inside), `klump-far` (on a way, the klump's feet more than 16 pt from
the top of his cap) and `appears` (he shows or goes whole on a spot, with no door open and no way). The table's `klump
in sight alone` section lists the spans of the first, or `never`. The table's `forced` section lists each showing of an
event the recipe's steps forced (`event <kind>`, `event <kind> once`), with its kind and its first and last second: an
event forced on shows again as soon as it ends, and each time is a row of its own, so an expectation after the first
showing's last second sees the next one (a rainbow forced on is held all the while, and is one row). It is the whole moment's, as the route is, since it reads no frame. The
`conditions` section lists each of the format's conditions that held at some tick (`day`, `dark`, `asleep`, `lit` and
the rest), each span it held over with its first and last second, so when `day` ends at a sunset is read from the
table, not from a picture; it too is the whole moment's, from the run's states, and reads no frame. `look`'s state
carries the conditions that hold on its tick as `flags`. The man's state carries `onWay`, `wayPlace`
(the way's place), `inside` (the walker has him out of sight; false under a script's hidden step) and `door` (how far
a door stands open, 0 to 1; absent when none swings). It carries `carries` (the thing in his hands), `down` (`{thing,
x, feetRow}`: the thing he set down and his left edge and feet's row as he set it down; absent while none stands down)
and `between` (the two places he is between, in the order he goes: on a walk the one he comes from and the one he goes
to, on a ride the places of the track's keys either side of where he is; absent at a place) and `ride` (the track he
rides, of a step that names several the one its round picked; absent off a ride). Its `shown` lists only the
items the doc marks `hidden` that a running script shows, what the script alone brings into sight: an item in sight
anyway is not counted, though the script names it. An app built before these fields says none of them, and the studio
reads its state as before.

### `look <theme or scene> --moment <name> [--size …] [--time <s> | --tick <n>] [--zoom <x>,<y>,<w>,<h>@<scale>] [--map] --out <folder>`

The moment run to `--time` (else its watch's `to`, else what its `expect` needs), landing on the first tick at or
after it, ⌈24 t⌉, as an expectation's `at` is judged; or with `--tick` to that tick outright (the two are refused
together). Then `whole.png`, the frame at a pixel a point, first; a ruled zoom of each of the watch's regions and of
`--zoom`, magnified by a whole number, its rulers numbered in the window's pixels from the left edge and the top, the
same numbers `--zoom` takes; and with `--map` the map, every place, item and the horizon boxed over the frame (for a
glyph theme `map.png`, each layer's box as `layer:<name>` counts it outlined and named in its colour, the labels kept
apart, and the text naming the layers and fields that have no box). Its
text is `landed: tick <t> (<s> s), …`, a line a picture and the tick's state as JSON (with the conditions that hold,
`flags`); with `--json` the landing is `landed`. A frame over 2000 px a side gives no whole picture and no map, and
says so.

### `clip <theme or scene> --moment <name> [--size …] [--from <s>] [--to <s>] [--every <ticks>] [--region …] [--around <tick>] --out <folder>`

The moment run over its watch (or `--from` to `--to`, which a moment without a watch needs), and its region (the
watch's first, else `man`) drawn as numbered sheets of at most 12 cells in reading order with the tick under each,
at most 4 sheets; a region too wide for four cells across within 2000 px is laid three, two or one across instead; a slice, one row of the region a tick; a moving
picture at 24 frames a second for the person; and with `--around` a strip of five cells around that tick. Its text is the
pictures and the cells' states as JSON. `--sheets <n>` allows up to 16 sheets, answering with the first; too many cells
are refused with the `--sheets` they need. The moving picture is written a frame at a time, so memory holds one frame
whatever the length: up to 30 s it is `clip.png`, a lossless moving PNG at 2 px a point; over 30 s up to 300 s it is
`clip.mp4`, H.264, each scene pixel magnified by the largest whole scale up to 4 that keeps both sides within 4096 px
(the sides padded to even with the pictures' ground). A clip over 300 s, a region too large, or a file that passes
256 MB has no moving picture: its sheets and slice are made, and the first sheet's line (and its `note` in the JSON)
says why and what fits. Lagoon's strip, 250 × 390 for 115 s, is a 1000 × 1560 mp4 of 8 MB in about 13 s. For `man`, a
tick at which his box lies wholly outside the frame (under the lower edge on a ride) has no cell and is listed as
left out; a clip with no cell left is refused. An item whose own period is longer than the clip is said.

`--region` (and `diff`'s `--inside`) is `man`, `item:<id>`, `place:<name>:<margin>`, a watch's rectangle
`right:<n>,up:<n>,<w>x<h>` (its left edge from the right edge, its top over the horizon, as `{"fromRight", "up",
"width", "height"}` in a watch) or a box `<x>,<y>,<w>,<h>` in the window's pixels from the top left, as `look --zoom`
counts them (`{"x", "y", "width", "height"}` in a watch). A box that does not lie wholly inside the frame is refused
with the frame's size. The strip right of the text at 960 × 600 is `--region 710,0,250,600`.

### `what <theme or scene> --moment <name> [--time <s> | --tick <n>] [--size …] (--at <x>,<y> | --row <file>:<line> | --rests man|item:<id> | --pixels man|item:<id>|carried) [--moments <file>] [--value n=v]… [--out <folder>]`

What lies at a point, front to back, drawn by the engine one thing at a time from what each layer last drew (a held
layer's things are where it drew them, not where the director wants them): each thing's kind and name, the plate or
flipbook it shows with that thing's chain, a hint of which of the plate's shapes holds the point, and its layer's row;
his line has his pose, place and what has him; the engine's layers come last, as layers. With `--row`, the things
whose chain passes through the row, the items that show them, and with `--out` `row.png` with their boxes; a row that
makes nothing is exit 1 with the nearest rows that do. With `--rests`, the row of the thing's lowest pixels and, a
line a column of them, what lies in the row under it, front to back as `--at` names it (`412  item deck in land,
layer sky`): the grounds for a `rests:<a>:<b>`, whose b is the first of a line, in one call; a thing not drawn at the
tick is exit 1. With `--pixels`, the thing's own pixels on the tick, nothing in front of or behind them: its box in
the window's pixels, its colours, its lightest and darkest pixel and mean luma as `pixels --stats` gives them, and the
box as `pixels --grid` gives it (none, with the line that says why, for a box over 64 a side or of more colours than
the signs). An item is drawn again alone by the engine, its colours made straight; `man` is his figure as his overlay
draws it, what he carries laid in it, with the hand point of his pose and frame (`hold`'s or `lead`'s, turned as he
faces), the pixel a carried thing's grip is laid on; `carried` is only what he carries, named by his state's
`carries`, or the line "he carries nothing on tick <n>", exit 1, as for a thing not drawn. The tick is `look`'s: the
first at or after `--time`, or `--tick` outright. `--moments <file>` finds the moment among that file's, as `diff` has
it, for a moment kept apart from the theme. A source changed since the bake is said first. The MCP tool `what` takes
`rests`, `pixels`, `tick` and `moments` too, and returns `row.png`.

A glyph theme's `what` takes `--at` in the window's pixels (the layers and fields that draw there, front to back) and
`--pixels layer:<name>`: the layer's own pixels in its box as a grid, or, over 64 a side or 66 colours, as
`pixels.png` in `--out` (a fresh temporary folder without it), magnified or reduced to fit 2000 px, and the line says
by how much. The MCP tool returns that picture.

### `pixels <png> (--at <x>,<y> [--at <x>,<y>]… | --box <x>,<y>,<w>,<h> [--grid | --stats] | --count <#rrggbb> | --stats) [--json]`

A picture read as text, for an agent without an image library: a point's colour and alpha (several `--at` give a
line each, led by the point), a box of at most 64 a side as rows of `rrggbb` words, or the number of visible pixels of
a colour. With `--grid` the box is a sign a colour, the commonest colour the plainest (`#`, `+`, `*`, `=`, then
`a–z`, `A–Z`, `0–9`), a transparent pixel `.`, and under it the legend: each sign, its colour (and its alpha when not
255) and its count; a box of more colours than the 66 signs is refused with their count. With `--stats` the box, or
alone the whole picture: how many visible pixels and colours, the lightest and the darkest with their places, and the
mean luma (0.2126 r + 0.7152 g + 0.0722 b of the colour's bytes, 0 to 1). The reader's caps are the references' (4 MB,
4096 a side).

### `pixels --diff <a.png> <b.png> [--box <x>,<y>,<w>,<h>] [--out <file>] [--json]`

Two pictures of one size compared pixel by pixel, colour and alpha: how many pixels differ and the box around them,
exit 1 when any does; with `--box`, only within it. Pictures of two sizes are refused. With `--out`, one PNG of the
part compared: a, b, and b with each differing pixel marked and their box outlined, side by side, or one above the
other when three across pass 2000 px. Neither form reads a theme, so neither prints an engine line.

### `diff <a> <b> --moment <name> [--size …] [--time <s> | --tick <n>] [--inside <region>] [--moments <file>] --out <folder>`

The moment, found among the first theme's and then the second's, run in both scenes to the tick `look` would run it
to, or with `--tick` to exactly that tick, an odd one too (`--tick` and `--time`
together are refused): `before.png`,
`after.png`, `outline.png` with every region that differs boxed, and a pair for each of the three largest, before and
after side by side (or above each other when they do not fit), with where the measures differ. With `--inside`,
where the change was meant, a region outside it is flagged and exits 1. A scene file as `a` finds its folder's
moments, its references' and the sheet's, as the folder would; `--moments <file>` reads the theme's own moments from
that file instead (and the references from the folder it lies in), so a scene file taken out of git
(`git show HEAD:Themes/sea-railway/sea-railway.scene.json > /tmp/old.scene.json`) is diffed with
`--moments Themes/sea-railway/moments.json`, with no theme folder unpacked. A moment whose `start` stands him at a place
the second scene lacks is refused as `the start's place <name> is not in <b>`. A moment in neither theme is refused with
both places named: `no moment called <name> in <a's folder> or <b's folder>; --moments <file> reads them from
elsewhere`. The MCP tool takes `tick` and `moments` too.

### `page <spec.json> --out <folder> [--size …] [--no-cost] [--no-open]`

A page of variants by moments for the person, written to the folder with its pictures beside it and a copy with every
picture inside it, and opened in his browser. The spec is `{"title": …, "intro": [lines], "columns": [{"title": …,
"scene": <theme folder or scene file, from the spec's folder>, "tag": …, "facts": [[word, what]], "text": …}],
"rows": [{"moment": …, "label": …, "note": …, "night": <a second moment for the Dag/Natt switch>, "clip": true}],
"closing": [lines]}`, 1 to 4 columns and 1 to 16 rows. Every picture has a label (A1, B3) for the person to answer by;
each column has a band of its gates (`check`, the budget, the measures and, unless `--no-cost`, the cost). The
folder must be missing, empty or the page's own (`.cozydev-theme-page`). The labels name pictures; the person answers
with the page's answer, below.

A column may carry `"values": {"tea.pot": 3, "lit": true}`: the theme baked with them. Then a "Baseline" column, the
theme without values, stands first and does not count towards the four, and a value column's gates are its variant's
(`check` of its scene file, without the theme's moments). With `"baseline": false` in the spec no baseline is put
first: the variants stand as equals, lettered from A, and the first is what the difference row compares with. A row
may carry `"question"`, its own text `"options"` (`[{"id": "keep", "text": "står kvar"}]`, in place of the columns),
a `"proposal"` (an option's id, the column's letter as the author wrote it, which moves with the columns when a
baseline is put first, or `"baseline"` for the baseline put first; a page without one refuses it) and up to three
close `"views"` (regions). The spec may carry `"moments"` of the page's own (none named as one of the theme's) and a
`"size"`, which `--size` overrides. The page opens at 2×. The difference row compares each column with the first
over the row's last watch.

A clip is stored at 1 px a point, as `clip` writes it: a moving PNG up to 30 s, an mp4 over it up to 300 s, at most
256 MB. The page plays an mp4 from its folder (`<video>`, looping, without sound), as large as the moving PNG would
be; the copy with every picture inside does not hold it, and shows the clip's first sheet with a line naming the file
in the folder. A clip whose moving picture could not be made (too long, its file too large) shows its first sheet
with why under it, and the command prints a line `A2: <why>` for it.

On the page: under each row its question, options (the proposal marked "Förslag") and a note; above the gates a free
field, "Ta dina förslag" (each row without a pick takes its proposal, checked), "Kopiera svaret" and a box that
always shows the answer: a line `cozydev-page <8 hex>` and one line of JSON with each row's pick, whether it was
proposed, its note and references, the free text and the unanswered rows. A click on a still or a zoom appends the
thing under it to the row's note (`[lighthouse things.js:74 item:fishLantern t=480]`); a second click on the same pixel goes
one thing deeper. Clips take no clicks, and the sheet beside a clip is not built yet. A selected still flips with `f`
to the same row in the next column, in place and only once its pictures are decoded; `d` lays the column's mask of
what differs from the first over it, `m` rings him in a whole frame, `Escape` lets go. A flip shows what changed, not
which is better. Questions go in the chat.

### `review <theme or scene> [--moments <name>,…|--set <set>] [--against <theme or scene>] [--size …] [--value n=v]… [--runs] --out <folder>`

A packet for a reviewer who did not draw the theme: `PACKET.md` (how to read it, the checklist, each moment's
reads-as lines, what held of its `expect`, the measures' findings and its pictures) and `review.json`. With
`--against`, each moment's two whole frames side by side in both orders, and one pair of the first scene beside
itself; only `review.json` says which, so the reviewer gets `PACKET.md` and the pictures, not it. The folder must be
missing, empty or the packet's own (`.cozydev-theme-review`). Each moment gets a sheet for every watch, the contact
table (the runs table only with `--runs`: in the eye trial of studio pass 2 judges found no motion fault from it and
two of three from the sheets), his board for each pose it shows beyond standing and walking (`board-<pose>.png`) and each sibling's
whole frame. A moment that ends with him outside the frame is followed, not refused: its look says he is outside the
frame and shows his last place in it.

### `stage <theme or scene> <moment> [--window <n>] [--app <name>] [--value n=v]… [--shots <s>,<s>…] [--out <folder>] [--compare] [--end] [--anyway]`

The moment played in a cozydev started with `COZYDEV_DEV=1` (by `app start`, below), through the remote: `reset`, the world
pinned, `restart` so the seconds count from 0, a `caption` naming the moment and what it forces, then each step at its
second or when its atoms hold in the app's `state`, polled. It says each word sent, each step's second, each
expectation as the app held it, and his route. It waits up to 5 s for the app's socket before it says nothing
listens. It refuses before anything is sent a moment that stands him, one whose step waits on a sight atom, or one that is a shot's whose flags the remote cannot
say, an app that does not answer `state`, an app with no window, a scene the app does not show (the tool bakes the
theme, with `--value`, and compares its digest with the one `state` names, and says "run app start again" when they
differ, so a play is never of another scene), and a Mac nobody has touched for longer than the app's saving mode
allows (20 minutes in `full`, 5 in `saver`, as `state`'s `saving` says), or would be before the end of a play that is itself shorter than that (a longer play is played, with a note that it needs a touch on the way): "the Mac
has been untouched for N min; the scene stands still until someone touches it". A recipe that sets its own `motion` is not refused for it, and
`--anyway` plays it and marks the record `guiding`. Then it arranges the judged window before the play's `reset`: a
window that draws nothing (covered by another app) is sent `front`, and one that is still hidden after it (a
locked screen, a display asleep) is refused as before (`front` activates the app and raises only its lowest-numbered window, and the
refusal of a window of another number says so); in `saver`, where a window behind another app is held still
rather than hidden, a still window is sent `front` too (unless the recipe asks for still), and one still held still
after it is played with the note; a window of another size than the moment's (`sizes`, 960×600
by default; `full` is not sized) is sent `size`. The first line says the judged window's number and its size in
points as `state` then names it beside the moment's ("window 1: 960 × 600 pt, the moment's 960 × 600"), and the
words sent first; a window the app could not size (full screen) is said there ("not sized: the window is full
screen") and played at the size it has. While the judged window is hidden the play holds the scene and goes on when it is
back. It stops with an error when the judged window stops drawing during the play, when the app reloads its scene
file during it, and when the scene's seconds stand still for 10 s of polls. A window held still (idle, Low Power,
Reduce Motion) is said in a note, unless the recipe asks for `motion still`. The first line also names the scene file
the app shows. With `--compare` the moment is run in the tool too, at the judged window's size and without drawing, and
where his routes differ is said. With `--end` it sends `reset` after any play that ended, even one whose
expectations did not hold or that stopped with an error. Exit 1 when an expectation does not hold, a step gave up, or a
step was not sent before the play ended (said as such).

`--shots 2,6.5` takes the app's picture at each second (`frames 3` around it) and puts the tool's picture of the same
tick beside it, in `--out` (a fresh folder by default). The app's director stands at tick floor(seconds × 24) when it
answers, and the reply to a word says "taken at <s> s · after tick <N>"; the tool's picture is of tick N + 1, since
the app computes a frame about one link period before it shows it. Each pair has the app's picture, the tool's, the
outline of where they differ and the verdict within a tolerance. What the app's picture lacks, and the page says so
every time: the terminal's text, and what Core Animation draws (the fireflies, the tab's glow, the caption). The
comparison was run after two alignment faults in the tool were fixed: noon 4 of 4, tea-break 4 of 4, 48 consecutive
frames 48 of 48, and tea-then-asking with a word in the middle 5 of 5, all within tolerance: the app draws what the
tool draws. A moment played as an agent (the `agent` key) is not run in the tool: its shots are the app's pictures
alone, and `--compare` is refused.

### `app start <theme folder> [--app <name>] [--value n=v]… [--size WxH] [--saving full|saver]`, `app start --bundled [--cut] [--app <name>] [--size WxH] [--saving full|saver]`, `app stop [--app <name>]`

The checkout's `cozydev.app` started on the theme with `COZYDEV_DEV=1`, under a short name (`[a-z0-9-]`, at most 16; `main` by default), built
first when a source is newer. Its state is under `/private/tmp/cozydev-<uid>/<name>/` (a path short enough for the
socket), with `remote.sock`, `theme.scene.json` (the scene file the app watches), `app.json`, `frames/` and the player's files. Run again with the same
name it bakes the theme (with its values) and the running app reloads the scene, and returns once the app shows it; an
app that refuses the bake says why at once (its `state`'s `refused`), and one that says nothing in 10 s is an error; a second name is a second app beside
the first. `--size` is the window's (960×600 by default); `--saving saver` starts it in the saving mode that stills a
scene sooner when another app is in front, which with a tab's alarm gives `motion alarm`. `app stop` quits it.
`--bundled` starts the bundle's own themes instead, with no `COZYDEV_THEME` and no bake, so the Themes menu and the remote's `theme <id>` work. Its record has `bundled: true` and as digest the sha-256 of the bundle's `themes/bundled.json`. A fresh name's state folder has no choice and shows Lighthouse, and its themes folder is empty until the run itself adds to it (`theme add`): an app started by the tool never lists the user's own themes; a second start on the same name shows the theme picked last, as a user's second launch does. A second `--bundled` start while it runs answers `running` (and keeps its `--cut`, `--size` and `--saving`: `app stop` first to change them); a start of the other kind on a running name stops it and starts it anew. `--cut` (only with `--bundled`) sets `COZYDEV_THEME_FADE=0`, which makes a switch a cut in place of the dip to ink. `--bundled` with a folder or `--value`, and `--cut` without `--bundled`, are refused with exit 2. The bundle counts as stale when `Themes/bundled.json` or any scene file on it is newer.
`remote`, `stage`, `frames` and `moment save` take `--app <name>`, and the MCP tools `stage` and `state` take `app`.
With no `--app` they reach, in this order: the app whose state folder `COZYDEV_STATE_DIR` names, when it is set and not empty; the app `app start` started under `main`, when its record's process still runs; the person's own state folder. `stage` and `frames` say which app they reached by its name in their frames and record. Nothing is made while looking.
The tool `player` is what runs in the tab of such an app, and is not started by hand.

### `export <theme folder> [--out <file>] [--add] [--json]`

Bakes the theme, holds it to `check`, and writes `<id>.cozytheme`, the scene file's bytes under the name a person
hands to cozydev: in the theme folder, or at `--out`. The id is the baked scene's own name, the one in `cozy.theme`
(the folder's and the manifest's may differ). The output is the origin's line, then `export: wrote <file> (<bytes>
bytes)`, and with `--add` a line that names the studio window it stopped (`export: stopped the studio's window
main`) or that it stopped none, then `export: opened with cozydev, …`; with `--json` the id, the file, the bytes, the
apps stopped and whether it was opened.

It refuses, with exit 1 and no `.cozytheme` written, a theme whose name is not an id cozydev takes (lower-case
letters, digits and -, at most 40: an underscore is a manifest's but not an id; the message gives the rule and the name
and says to rename the theme), one named as a theme cozydev ships (`bundled.json`'s ids, a checkout's or the bundle's),
and one that `check` gives a FAIL, each failing finding's rule and detail in the message. The app's reader holds a
file to its caps and never runs `check`; the other fails can only stop a theme here, and the flash gate
stops one here and again in the app (below). The bake's
own scene file is written as any bake writes it, refused or not. An `--out` in the person's own themes folder (`themes/` in the state folder as the app finds it,
`COZYDEV_STATE_DIR` or Application Support, a link to it included) is refused before anything is baked: the tool never
writes there, and a theme gets there only through the app's question (`--add`). `watch` does not take a `.cozytheme` for a save.

With `--add` the file is then opened with the tool's own app (`open -a`: a checkout's `build/cozydev.app`, or the
bundle the tool lies in), which asks before it adds it to My Themes, and one line more says so. Before that, every app
the studio started (`app start`, a record under `/private/tmp/cozydev-<uid>/`) whose process runs that same app is
stopped: an open goes to a cozydev already running, and only one of them can take the file, so the person's own app is
the one that asks. An app this command runs inside (the tab it runs in belongs to the app, or one above it) is never
stopped.

### `share <theme folder> [--out <file>] [--open] [--json]`

Bakes the theme, holds it to the gates and writes one file, `share/<id>.share.json` in the working folder (or at
`--out`; the folder is made), for the person to drop into the repository's issue form "Share a theme". It sends
nothing: the tool never talks to the network. With `--open` it hands the form's fixed address
(`https://github.com/cozydevapp/cozydev/issues/new?template=share-a-theme.yml`, built from `ThemeShare.repository`, the
one place the repository's address stands) to `/usr/bin/open` and shows the file in the Finder (`open -R`), after the
file is written; the address carries nothing about the theme or the person.

It refuses, with exit 1 and no file written, in this order: a tool whose list of the shipped themes is missing or names
none (as `export` refuses it); a bake that fails; a scene name that is not an id, or that is not the manifest's name, or
that is one of the five's (a row of the list without `community`; a shared theme's id passes, as its new version); a
source the manifest lists in a subfolder (each file's name in the shared file is a plain name, and `bundle.sh` expects
`Themes/<id>/<id>.scene.json`); a `manifest.json` or `moments.json` that is not a plain file of the folder, a link
included, so nothing outside the folder is shared in its name; an `author` in `cozy.theme` with no letter or digit left
once cleaned (`ThemeCatalog.author`), or the skill skeleton's `YOUR NAME`; a `license` other than `MIT`; a FAIL in
`check` on the folder, so the theme's own moments are held; and a file over the caps a received file is read under (`SharedTheme`: 40 names, 4 MiB a text, 16 MiB in all), with the cap named.

It measures no cost: what the scene costs to draw is measured where the file is received (`receive`), as guiding numbers
for the one who looks at the theme.

The file is one JSON object: `format`, `files` (`manifest.json`, `moments.json` when there is one, and each source the
manifest lists, name to text), `scene` (the baked scene's text) and `report` (the bundle's stamp, and `check`'s
findings that are not fails, a line each). What lies in the folder
without being listed (notes, an older source, references, pictures) stays, and the output names it, each by its plain
file name; the bake's scene and map and the theme's export (`<id>.cozytheme`) are the bake, and are not named. The file never
holds a path, a user name or a picture: the report's lines have the theme folder, the working folder and the home
folder taken out, each said as a word in its place. The public name is the theme's own `author` and nothing else.

The output is the origin's line, the warnings, what was left out, `share:
wrote <file> (<bytes> bytes)` and one line of what the file holds; with `--open` it ends `share: opened the form; drop
<file> into it`. With `--json`: the id, the file, the bytes, what was left out, the warnings and whether the form was
opened.

### `receive <issue number | file> [--accept] [--json]`

Takes a shared theme in, in a checkout only (the bundle's tool refuses it, as `ToolHome.checkout(for:)` refuses a
command that needs the repository). A number is an issue of `ThemeShare.repository`: `gh issue view <n> --repo
cozydevapp/cozydev --json author,body,comments` reads it, and the file taken is the latest attachment its author posted,
in the first post or in a comment of their own; an attachment someone else posted is never taken, and the output says
which file was taken and of how many. An address counts only when the whole of it is
`https://github.com/user-attachments/files/<digits>/<a plain file name>.json`. The bytes are fetched with `gh`'s token:
`gh auth token` is handed to `curl` as a header on its stdin (so it stands in no process's arguments), and curl follows
the redirect over https only, at most 16 MiB. A download that fails is a refusal that says to save the file from the
issue by hand and give it: `scripts/theme receive <file>`. Anything else given is a file. GitHub is only read: the
command closes no issue and writes nothing there.

It refuses, with exit 1, before anything is written: an issue author that is no GitHub login (1 to 39 of letters,
digits and `-`), an issue with no attachment of its author's, a file over `SharedTheme`'s caps or with a name that is
not plain, and a manifest whose `name` is no id or is one of the five's. Then `build/received/<id>/` (git-ignored) is
made anew: `theme/` holds the file's sources, baked again there in the bake's sandbox; a bake whose `cozy.theme` name is
not the manifest's is refused, naming both. The id, the title and the author said and recorded are the bake's made here,
never the file's own: whether the bake is byte for byte the file's `scene` is said, and when it is not, with the file's
stamp and what its scene claims, as information, since the bake made here is what would ship.

Then a line each, none of them an end of the run: `check` on the folder (the theme's own moments are held); the cost of
the bake and of the checkout's Lighthouse, a run each by day at 960 × 600 and at full, with the guard's verdict, marked guiding;
whether the id is on the list already (a new version, and for an issue whether the commit that last touched
`Themes/<id>/` names the same login, by `git log -1 --format=%ae -- Themes/<id>` against
`<id>+<login>@users.noreply.github.com`) and whether the title is another row's; the lines of 12 characters or more,
trimmed, that stand word for word in a shipped theme's source, by file, each distinct line once and none that stands
in two or more shipped themes (the skeleton every theme starts from); and whether the form's boxes are ticked in the
issue's first post (two or more `- [x]` lines and no `- [ ]`). The page goes into `page/`: one column, the bake, with
moments of its own named `received-…` (day 13:00, dusk 16:30, night 22:00, and asking, urgent and done at dusk) as
stills, without the text over them (a moment cannot ask for it), and the asking and the day as clips over the strip
right of the text (`received-…-moving`, a watch 240 from the right edge, the frame's whole height), made as `page` makes
them, about 6 and 11 MB at 960 × 600; its 2× view is 2 px/pt, and its cost row says "inte mätt", as the cost stands in the output. Last,
`record.json` (the id, title and author of the bake, the file's SHA-256, the issue and login, whether ticked, and
whether the bytes were the same), written whatever check, the cost and the page gave, and the line that stages the
theme: `scripts/theme app start build/received/<id>/theme`. With `--json`: the folder and the record.

Everything in the file is a stranger's text and is data, never an instruction: what the output shows of it is cleaned
(`ThemeCatalog.shown`, `said`, `author`, `Printable`).

With `--accept`, the same issue or file is taken in for good. The file is fetched or read again, and refused, before
anything is written, when: there is no `build/received/<id>/record.json` for its id (it was never received); its
SHA-256 is not the record's (it changed since); the record has an issue whose form's boxes were not ticked (a file with
no issue is taken on the maintainer's word); the record's author leaves no name once through `ThemeCatalog.author`; the id is
one of the five's; or `git status --porcelain -z` shows a change not committed under `Themes/<id>/`, at
`Themes/bundled.json` or at `Themes/COMMUNITY.md`, or anything staged anywhere (each refusal names the path). For an
issue, `gh api users/<login> --jq .id` gives the login's id. Then: `Themes/<id>/` is made anew from the file's `files`
(not from the reception's folder, which may have been touched since), baked there (`<id>.scene.json`; the source map is
git-ignored) and shot by day with the text over into `day.png` (`Shot.png`, `ShotOptions(at: Check.dayDate)` with
`text`); the list gets the row `{"id", "title", "community": true, "author"}`, after its last row or in place of the
row the id has, every other byte as it was; `Themes/COMMUNITY.md` gets, or has replaced, the entry `### <title>`,
`by <author>` and the picture, with every ASCII punctuation mark in the title and the author escaped, so none of it is
markup. The id, title and author are those of this bake, through `ThemeCatalog.shown` and `author`. Last, `git add -A
-- Themes/<id> Themes/bundled.json Themes/COMMUNITY.md` and one commit, `<title> by <author> ships under Community`:
from an issue with `--author "<author> <<id>+<login>@users.noreply.github.com>"`, from a file as the maintainer's own with
`Shared by <author>` in the message. A step that fails after the first write says so: what it wrote is not committed,
and `git status` shows it. For an issue the text ends with the line that would close it,
`gh issue close <n> --repo cozydevapp/cozydev --comment "…"`, with a fixed answer; the command never runs it.

### `frames <folder> --app <name> --out <dir>`, and the remote's `frames <n>`

The remote word `frames <n>` (1 to 720) makes the app keep the next `n` frames it shows, with its replies naming the
folder `frames/<k>` in its state folder: a row for each frame in `rows.jsonl` (the tick, the scene's seconds and day,
what was redrawn, what was presented when), the scene's picture `scene-<i>.png`, a PNG of each figure
`figure-<i>-<j>.png`, and a `done` file when the last is written or `stopped` with the reason (a hidden window, nothing
shown for 60 s, a writer that fell behind, a `reset`). Only one capture runs at a time and the newest 8 are kept. 720
frames are about 30 s and 152 MB at 960 × 600. A picture has no terminal text: the capture is of the scene's own
layers, with the figures drawn in. `frames <folder> --app <name> --out <dir>` composes a capture into whole frames in `<dir>`.
Without `COZYDEV_DEV=1` there is no capture and the drawing costs one check of an optional a frame; with it on, a
capturing frame costs about 0.04 ms more scene GPU (the budget is 0.2) and the app's CPU goes from about 12 % to 35 %.

### `cost <scene> [--size …] [--coarse] [--seconds 10] [--json] [--against <baseline>] [--spans-only]`

Measures what a theme costs the GPU: a live run at 24 Hz (default 10 s), every frame that draws timed as the app's guard
times it, then each layer, the compositor and the figures timed alone (240 draws each) for the table's rows. At
`--size full` there is a second live run on the 2-pt grid. The report is a markdown table with a layer a row (cadence,
texture, ms a draw, draws a second, ms a second, texture MB) and then the live run's lines: the frames, the two measures
below, ms/s, the worst second, the budget, the longest frame with the layers it redrew, and the guard's first step. It
exits 1 when the guard would step past what the size allows, or `--against` finds more than 1.25 × the baseline's ms/s.

**Two measures of a frame.** The *own passes* are the frame's passes timed at the ends of their vertex and fragment
stages, and counted as the time the stages cover together (passes the GPU runs side by side count once), without the
gaps where the GPU was on other work: the cost of the scene, never more than the span. The *span* is the
command buffer's `gpuEndTime - gpuStartTime`, which also holds those gaps, so it says how disturbed the Mac was.
The frame line of the budget (every frame at most 2 ms) is judged on the own passes; ms/s (and so the ratio against
`--against`), the worst second against 50 ms and the guard's first step stay on the spans. The live line gives the own
passes (median, max, the frames over 2 ms, and the frames with no time of their own, `untimed`, which are judged on
their spans), then the spans with
the words that they measure the Mac and not the theme, and a line `own passes: … ms/s` beside the ms/s the spans add
up to, compared with nothing. "longest frame" names the own passes' longest and the layers redrawn in it.

`--spans-only` runs the live run without the timer: the report then has no `own` in its `live`, the output says
"own passes: not timed", and the frame line is judged on the spans, as before the own passes were timed. A GPU that
cannot sample at stage boundaries, and a baseline recorded before they were timed, read the same way.

A line on stderr as each part starts (`cost: the live run, 10 s`, `cost: the rows, 240 draws a layer`), so the first
minute does not look hung; stdout holds the report alone, so `cost --json | python3 -m json.tool` is whole.

`--json` writes the report: `run` (and `coarseRun` at full size), each with `layers`, `compose`, `figures`, the
compositor's counts, `live`, `ioregMsPerSecond`, `withinBudget` and `firstStep`. A layer row has `width` and `height`
(its texture, which its memory is counted from) and `box`: the part of the layer's texture it draws (in the texture's pixels), over the rows' timed
ticks (the union of its items' boxes or its engine kind's quads), absent where the engine names none (the sky, the man's
layer, the compositor, and a layer with nothing to draw at the moments timed). `live` has the spans' `ms`, `maxFrameMs`,
`medianFrameMs`, `longFrames`, `worstSecondMs`, `long` and `msPerSecond` (as the table writes it), and `own`: `ms`,
`maxFrameMs`, `medianFrameMs`, `longFrames`, `long` (longest first, at most 16, with their layers) and `untimed`, and
when there are untimed frames `untimedMaxSpanMs` and `untimedLongFrames`. A frame none of whose drawing passes could be
read is untimed, not 0 ms; one unread pass beside read ones adds nothing. `long` holds the untimed frames whose
spans are over 2 ms beside the timed ones.

### `harden <scene file>… [--seed 1] [--count 1000] [--keep <folder>] [--patience 30] [--json]`

The project's own tool for the reader and the engine, not a step of making a theme. For each scene file a seeded
driver (`SceneMutator`) makes `--count` hostile variants, two of three fine (one to three numbers moved, a list's
end repeated or dropped, two elements swapped, a name set to another of its dictionary's) and one coarse (a key
removed or renamed, a value's type changed, a list doubled, a name pointing nowhere, the text cut, a key written
twice, a number no Double holds, a thousand brackets in front), and grows a fullest file: the scene's flipbooks and
plates repeated until one more would pass a cap, padded with spaces to the file's cap. Each is read by
`SceneDocReader`, and what it takes is drawn by the engine in four states. The cases run in children of the tool
itself, a chain a scene, the chains side by side, the fullest file in a child of its own; a child that ends by a
signal or a status other than 0, or says nothing for `--patience` seconds (it is then killed), has felled the case it
was on. The parent makes that case again from the seed and index, checks the digest against the child's, keeps it in
`--keep` (`<name>.scene.json.lzfse` beside a note of what was changed), and starts a child at the next case. The run
ends with a summary: the cases, how many the
reader took and the engine drew, the slowest read and draw, the largest footprint after a read, each fullest file's
outcome and the kept cases; exit 1 when one is kept. The same seed gives the same cases.

### `gates [--cases a,d0] [--file <cases.json>] [--against <checkout>] [--runs 3] [--anyway] [--out <folder>]`

The app's measuring gates, in the place of the hand-copied `gates.sh`, `run.py` and `tab.py`. Each case launches the
checkout's `cozydev.app` on its own state folder, sets it up (a date, a weather, remote words at their seconds, an
agent's steps played by the player in the tab, `theme`: a scene file, absolute or from the checkout's root, the app is
launched on, and `saving`: `"full"` (the default) or `"saver"`, the mode it is launched in; any other saving is refused
before the first run, and in `saver` a second without a frame under the motion `alarm` is not still), counts the app's GPU and CPU over a window of seconds, and quits it.
The built-in cases are `a` (a resting tab in front at night) and `d0` (a day with nothing of his own); a pass's own
come in a file of cases (`--file`). `--against` runs the cases for the other checkout's app too, in turn, `--runs`
times each, and the median of the pairs is the number. A run whose scene went still, wrote no stats, had a remote
word refused, had another app in front or had no row in the IORegistry for the app's process (before or after
the window; WindowServer's own missing row stays 0) is disturbed, says why as it ends, and is run again once. A run
the registry did not count twice in a row ends the command like the one that went still: the runs so far are
written with the reason and it exits 1. A run whose scene
went still while nobody had touched the Mac for 20 minutes (the limit of `full`, which the gates launch in) is not run
again: every run after it would stand still too, so the command ends there, writes the runs so far with the reason
(`stopped` in gates.json, a line in gates.txt) and exits 1. The command refuses a Mac that is not quiet
(a build running, a cozydev of the checkout, another `cozydev-theme` working, more than 60 s since input) and with
`--anyway` runs and marks the result as guiding. It holds the display awake itself. `powermetrics` needs root and is run by hand.

**A glyph case's file is judged first.** Before anything is built or launched, each case whose `theme` is a glyph file
(`.scene.bin`) is held to its folder: a file without its own map, one whose map names other sources than the folder's
(by name and SHA-256), or one that lacks a form its source declares (a case of the screen form would measure the strip)
refuses the whole command with exit 2, `gates: nothing was run:` and a line a case naming what is wrong and the bake
that makes it whole (`scripts/theme bake <folder>`). The forms declared are asked of the source's first run, fetched
from the run cache when it is there; when it is not, the command says so before it runs it (`gates: running <folder>'s
first run to learn its forms (not in the cache)`). Under `--against` the other checkout's files are judged by their
map and sources alone, since their source would run on this checkout's engine, and a line says so.

### `sitting <theme> --moments <a>,<b> [--against <checkout>] [--file <cases.json>] [--runs 3] --out <folder>`

The sitting that counts, as one command: `gates` (every built-in case and those of `--file`, this checkout's app
against `--against`'s, or else the main checkout's, found above `git rev-parse --git-common-dir`) into `<folder>/gates`,
and then `cost --sitting <theme> --moments <a>,<b>` against `Themes/lighthouse` into `<folder>/cost`, `--runs` times each, run
from the checkout's root. Run in the main checkout without `--against`, or with `--against` naming this checkout, it is
refused before anything is built. It refuses at its start as the two do (a build running, a cozydev of either
checkout, another `cozydev-theme` working, more than 60 s since input), before the bundles are built (after the
build the count before every run stands where the 60 s stood, so a long build does not refuse it), and it has no
`--anyway`: a sitting that does not count is run as `gates` and `cost --sitting`, which stay as they are.

The first line after the origin's says the plan: "sitting: <n> runs, about <m> min, and it will ask for a touch <k>
times" (or "no touch"), walked from how long the Mac has been still now. Every line, in the output and the log, begins
with the clock time, `HH:mm:ss`. The sitting reads whether the screen locks itself, from `sysadminctl -screenLock
status` (no root, no password; run with its input closed), so there is no `--lock-off` flag; with the lock off the plan
line says "the screen's lock is off". What cannot be read counts as on.

Before every run it counts: would the run end past its limit? With the lock on the limit is 8 minutes after the last
input (the screen locks at about 10); a run on screen (a gate) also has the scene's own, a minute short of when the
scene stops for want of input (20 minutes in full, 5 in saver, so a case launched in `saver` has 4). With the lock off
only the scene's limit holds for a gate, and the cost, which draws off screen, has none. When a run would end past its
limit it writes "touch the mouse or a key", waits until the Mac is touched and then until it has been still for
5 s, and goes on. No app runs between two runs of the gates (each run launches its own, which activates itself as it
starts), and the cost draws off screen, so there is no app to send `front` to; a run where another app was in front
anyway counts as disturbed, as in `gates`. A run's length is its case's `end` for a gate and the cost's 10 live
seconds for the cost (a cost run takes about 12 s in all). It says when a recipe's `start` and steps are passed over,
which the cost sitting does silently. The first line is the origin's, then each run's line as it ends, and at the end
a line a gate: each gate case's median app GPU on both sides, each moment's median ratio to Lighthouse, the machine and its
power. Exit 1 when the gates stopped on a Mac nobody touched; the cost is then not run.

### `cache [clear]`

The glyph run cache (above, "The glyph run cache"): `cache: <n> entries, <MiB> MiB of <cap> MiB in <folder>`, and
with `clear` every entry removed (`cache: emptied <folder>`). With `COZYDEV_THEME_CACHE=off` it says the cache is off
and exits 1. It reads no theme and draws nothing.

### `moment save <theme or scene> <name> [--window <n>] [--app <name>]`

What the app shows in its window now, from `state`: its day, weather and place, the signals that are on as steps at
second 0, and where he stands and in what pose as `start`. It is written into the theme's `moments.json` as `<name>`,
in place of a moment of that name or last; a save over one of the theme's own recipes says so, since its steps and
expectations are gone. Since it stands him, the saved moment is the tool's only: `look`, `clip`
and `measure` draw it, and `stage` refuses it. A name or a recipe `moments
--lint` would refuse is refused before anything is written. The file is written again with its keys sorted and its
own layout, so its other moments keep their content but not their spacing. It draws nothing.

### `mcp`

The same commands as an MCP server on stdio, for an agent: the project's `.mcp.json` runs `scripts/theme mcp`
(`alwaysLoad`), so a Claude Code session started in the repository has the tools `look`, `clip`, `measure`, `diff`,
`what`, `jobs`, `check`, `events`, `stage` and `state`. Each takes its command's flags as an object without the `--`, and answers with the command's
JSON, after its origin's line (whose engine drew, and whether it baked) as the text's first line, and, for `look`,
`clip`, `jobs` and `diff`, the first picture as an image: the whole frame, the first sheet, the first pair; `what`
gives its picture for a row and for a glyph layer's pixels too large for a grid. `check` (`scene`, `rules`, `forms`,
`densities`, `values`, `fresh`) and `events` (`scene`, `at`, `hours`, `form`, `values`) are a glyph theme's and draw
nothing. `look`, `clip`, `jobs`, `what` and `check` take `fresh`, which is `--fresh`; every call is run with `--no-wait`,
so a run another process is baking is answered at once with who bakes it rather than waited for. `state` sends the remote's word and returns the app's line. `stage` and `state` reach the app
named by their `app` argument (one started by `app start --app <name>`), else the one whose state folder the
server's environment names (`COZYDEV_STATE_DIR`), else the one `app start` started under `main` while it runs, else the default one, looked up at each call; `stage` also takes `shots` and `anyway`. A path is read under the project's root
(`CLAUDE_PROJECT_DIR`, else the folder it runs in), links and `..` resolved, and refused when it leaves it; an `out`
may also lie under the system's temporary folders (`$TMPDIR`, `/tmp`, `/private/tmp`); what a call writes and says is the `out` as it was given, though a link on the way (a worktree's `.superpowers`) leads elsewhere. An answer whose JSON is over 32 kB is a file: the whole answer is written to `answer.json` in the call's `out` (a fresh folder when it has none), and the text is its beginning and the path, every list of more than four cut to its first four and a count but for `findings`, `notes`, `pictures` and `expectations`, which stay whole; ask `measure` for `findings` first. A call with no `out` writes
under a fresh folder in the system's temporary directory and its text starts `out: <folder>`. It speaks the protocol
of the versions with the `initialize` handshake (2025-11-25 and before).

The server draws nothing itself. Each call but `state` is run by the `scripts/theme` of the checkout that holds its
scene (`b` for `diff`), links resolved: the worktree `.claude/worktrees/<name>` it lies in, else the root. Only those
count, so a theme that brings a `scripts/theme` of its own never has it run; a checkout without `Package.swift` and an
executable `scripts/theme` is refused. It runs as a child process in the root, with the server's environment and the arguments as an argv list.
Since `scripts/theme` builds whenever a source is newer, a call draws with the engine in that checkout's sources
however long the server has run, and the first call after a change to the Swift sources waits for the build (70–90 s
after a merge, minutes for a fresh worktree's first). A worktree needs `build/ghostty` linked for that build; a build
that fails comes back as `isError` with its last lines. `state` is answered by the server: it sends a word to the
app's socket and uses no engine.

In an app's bundle (`cozydev.app/Contents/MacOS/cozydev-theme mcp`) the server runs its own tool for every call but
`state`, whatever lies in the root: a `Package.swift` or a `scripts/theme` there is never looked for and never run.
The root is the folder the server was started in, or `CLAUDE_PROJECT_DIR`.

`scripts/theme mcp` starts the server without a build when a binary exists and the server's own sources
(`Sources/cozydev-theme`, `MCPServer.swift`, `MCPDispatch.swift`) are not newer, so a session gets its tools at once
after most merges. A checkout with no binary (a fresh clone), or one whose server changed, builds first, which takes
minutes; Claude
Code gives a server 30 s to start, so the project's `.claude/settings.json` keeps `MCP_TIMEOUT` at 300000 (5 minutes)
for that case. A call's own wait is Claude Code's `MCP_TOOL_TIMEOUT`, about 28 hours by default, and its idle limit
for a stdio server is 30 minutes (code.claude.com/docs/en/env-vars.md and mcp.md, read 2026-11-16), so a call that
waits for a build is not cut off, but one that works longer than that without answering is. A `check` bakes every form
and density it judges whatever its rules, so a whole check of a theme with a long bake whose runs are not in the cache
(the first after a change, or with `fresh`) can pass the limit: run it from the command line instead. The server's tool descriptions are read once a session: a change to them needs the
session restarted, or `/mcp`.

A command that exits 1 (a `measure` with a fail, an `expect` that does not hold in `stage`) comes back as a normal
result whose text has an `exit: 1` line before its JSON, not as `isError`; `isError` is for a call that could not
work (a bad argument, a path outside the root, a moment that does not resolve, or a `state` the app did not answer
with `ok`). After a change to the Swift sources, build the tool once
(`scripts/theme moments Themes/lighthouse`) before starting a session: `alwaysLoad` waits only about 5 s for the tools, and
a rebuild takes over a minute.

## The tests that are asked for

A plain `swift test` runs everything except the compare's whole run (`CompareRunTests.aWholeRunMakesEveryOutput`):
it takes about 2.5 min in debug, starts a headless Chrome and runs `npx -y esbuild`, which may reach the network
on a cold cache. `COZYDEV_WHOLE_RUN=1 swift test --filter aWholeRunMakesEveryOutput` runs it, on a Mac with node,
npx, Chrome and `~/solar-clawd`; without them it is skipped and says which is missing. Run it after a change to
`compare` or to `SolarPreview`. Each shipped theme's `ThemeKitTests` suite (`LighthouseMomentsTests` and the others) bakes
its theme in a temp copy once a run, in its setup, and fails every test when the committed scene file differs from it
by a byte (`shipped` in `StudioHelpers.swift`), so bake the theme after changing its sources or `cozy.js`; the four
`BakeTests.theShipped<Name>IsABakeOfItsSources` make the same check and hold `SceneEngineTests`, which cannot bake.
