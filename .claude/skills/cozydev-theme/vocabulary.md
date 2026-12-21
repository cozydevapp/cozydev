# The vocabulary

How to read cozydev's scene format, and what each piece of it is called. This page teaches the format; it does not
copy all of it. The format is defined in four places, which agree (after plan 5 it is to be described in one place,
ruling R43, and this page regenerated from that):

| what | where |
|---|---|
| every key, its type, and a comment on what it does | `reading/SceneDoc.swift` |
| the engine layers' params and their defaults | `reading/EngineParams.swift` |
| the rules across the doc (references, ranges, motion, the man's graph) | `reading/SceneDocValidation.swift` |
| the caps | `SceneDocReader.Caps` in `reading/SceneDocReader.swift` |
| the calls a theme makes, and the checks each one runs | `reading/cozy.js` |
| the man's poses | `reading/ManPose.swift` |
| schedules' `when` | `EventCondition` in `reading/SkyEvents.swift` |

When this page and the source disagree, the source is right. Say so in your report.

## The grid

- **A scene pixel is 1 pt**, shown as 2 × 2 device pixels on a Retina screen. Shapes are drawn smooth, with
  antialiased edges. `cozy.js` rounds a shape's coordinates and lengths, and a screen's ramp's ends, to 1/16 scene
  pixel at the call; places and anchors are whole numbers, and a lamp's rect and the engine's params are taken as
  given.
- **Places and anchors** are whole numbers within ±4096. x counts from the window's left edge, or with
  `fromRight: true` from the right edge to the thing's **left** edge. y counts **up** from the horizon row.
- **Inside a plate or a flipbook frame** x runs right and y runs **down** from its top left, and every shape stays
  inside its box (a line's ends grown by half its width included).
- **An item's box hangs from its anchor by its top left.** A plate H tall whose bottom should stand on the horizon
  has anchor y = H; a plate at y 0 hangs below the horizon.
- **A place used as a point** (a beam's `origin`, a lamp's `at`, a fire's or a smoke's `at`, the sea's `lights`, the
  events' `ground`) is that point: x is its distance from the left edge, or with `fromRight` from the right edge, and
  y is its height over the horizon. Only for the man and for an item's box does a place or an anchor mean a left edge.
- **What lies under the horizon.** The sky layer's gradient runs from the window's top to its bottom, horizon or not:
  the horizon is only the row places count from. The engine's `sea` is a strip of water from the right edge, a few
  rows deep; everywhere else under the horizon the sky shows. A land theme lays its own ground as plates. A plate is
  at most 1024 wide and the window is 1512 at full screen (and wider on a bigger display), so lay the ground as two
  or more plates side by side, one anchored `fromRight` and one from the left, overlapping in the middle.
- **The man** is 23 wide and 22 tall standing, drawn one point a pixel of his
  (`SceneGrid.manPointsPerPixel = 1`, `manScale = 1`) from the baked sheet; a frame may reach outside his box (an arm
  raised, blown in a gust), and the box alone places and moves him. What he holds goes where `cozy.manPoint` says. Places lie on
  whole multiples of `SceneGrid.manScale` (the bake gives it as `COZY_MAN_GRID`); while it is 1, any pixel will do.
  A place is his **left edge** and the row **his feet** stand on, not his middle. He walks 12 pt a second and runs
  24 (`COZY_WALK_SPEED` is the walk).
- **The window** is 960 × 600 pt by default and 1512 × 982 pt at full screen on a 14-inch MacBook Pro. Scenery that should
  keep to the right edge as the window changes counts `fromRight`.
- **The text and the strip.** The scene is drawn over the whole window and has no margin of its own, but the app
  makes the terminal narrower than the window so that the scene keeps room at the right (`TextWidth` in
  `reading/TextWidth.swift`): the text is the narrowest of the window, 120 columns, and the window less
  240 pt. It ends 720 pt from the left in a window 960 wide and at about 1010 pt at full screen, so the theme's own
  strip is the right 240 pt of the one and the right 500 pt of the other. A theme's subject stands there, as Lighthouse's
  lighthouse does (its middle 115 pt from the right edge); what lies under the text is the engine's sky and far
  things that dissolve (`visions.md`). A window too narrow for 80 columns and the strip gives up the strip first, and
  the settings can turn either limit off, so the text may still come over the subject: R1 holds everywhere.
- **The horizon** is the share of the height below it, 0.2...0.6 (Lighthouse 0.38).
- **The sky's unit** (`unit`, 4...64 scene pixels) is what the engine measures the sun, moon, clouds, sea, rain and
  events in. Left out, it is solar-clawd's own, max(4, round(height / 60)), so the sky grows with the window. A
  theme whose scenery has a fixed size sets it (lighthouse: 16.5).
- **Ticks** are 24 a second. A layer's `cadence` is how many ticks between its draws: 1 every tick, 24 once a
  second, 240 every ten seconds, 0 only when it changes (its palettes move with the sun, a condition flips, a
  script shows or hides an item).

## The calls

Every call checks its arguments and throws a plain error naming the call. `t` is what `cozy.theme` returns.

```js
const t = cozy.theme({name: "hill", title: "Hill", author: "…", version: "0.1.0", license: "MIT", horizon: 0.38, unit: 16.5});
t.rim([[-10, 0], [0, 0.65], [15, 0.9]]);            // the glyph rim's alpha by the sun's elevation, rising; once
t.palette("land", [[-12, ["#0b0d1c", "#141733"]], [8, ["#3d5a3a", "#5f7d4e"]]]);
        // inks by the sun's elevation (−90...90, rising), blended between stops; 1...31 colours, the same count in
        // every stop, 1...12 stops; a shape names an ink by its index, from 1

const p = t.plate("hill", "land", 200, 40);         // width × height, 1...1024 each, whole
p.fill(1);                                          // a box over the whole plate
p.box(0, 20, 200, 20, 2);                           // x, y, w, h, ink[, screen]
p.ellipse(100, 20, 60, 12, 1);                      // cx, cy, rx, ry, ink[, screen]
p.taper(100, 4, 40, 10, 24, 2);                     // cx, top, bottom, topWidth, bottomWidth, ink[, screen]: level top and bottom
p.poly([[0, 40], [90, 2], [200, 40]], 1);           // 3...64 points, nonzero fill, ink[, screen]
p.line(10, 30, 60, 26, 1, 2);                       // x0, y0, x1, y1, width (1...64), ink; round ends, no screen
p.stripes(0, 30, 200, 10, [1, 2], 2);               // boxes `band` rows tall in turn, one ink after another
p.mirror();                                         // appends every shape so far mirrored about x = width / 2
p.count();                                          // the shapes so far (256 a plate at most)

cozy.screen(4, 45, 0.5);                            // pitch 3...64, angle −90...90, level 0...1
cozy.screen(4, 45, 0.6, {x0: 0, y0: 0, x1: 0, y1: 40, to: 0.1});   // the level ramps from (x0, y0) to (x1, y1), in the plate's own coordinates

t.flipbook("blink", "land", 6, 6, 8, (k, f) => {    // name, palette, w, h, frames (1...1440), draw frame k with f, options
  if (k % 4 < 2) f.ellipse(3, 3, 2, 2, 2); else f.box(2, 2, 2, 2, 2);
}, {fps: 4, boil: false, hold: false});             // fps more than 0, at most 24; 64 shapes a frame; hold: the last frame kept, no loop (from the step that shows it, or from scene time 0 for an item no script shows)
        // frames that draw the same shapes are stored once and played through `play`: at most 128 drawings a
        // flipbook, and only drawings count toward the doc's 1536 frames

t.place("door", {x: 300, y: 20, fromRight: true});
t.path("door", "inside", "door", 3);                // walk (no seconds), hidden or door (seconds, ≤ 600; a door ≥ 2), or script (below)
t.path("hatch", "balcony", "hidden", 6, {from: way, to: way});
        // a hidden or a door edge may carry a way at each end, the short clipped movement that takes him out of or into
        // the place (a walk edge has none). A way is {out, into, clip: {x, y, width, height}, tucked}: `out` keys
        // {t, dx, dy, pose (walk), facingRight, open (0)} go from outside the clip at t 0 to the place's point (dx 0,
        // dy 0); `into` (left out, `out` is played backwards) starts at the point and ends outside the clip. dx and dy
        // are whole scene pixels from the point, x right and y down; the clip is a rectangle from the point (his left
        // edge, his feet's row). t is a whole number of ticks (24 a second), rising; a way has at most 48 keys and takes
        // at most 4 s; no key is more than 12 pt a tick from the one before; the first key of `out` (the last of
        // `into`) leaves his box (23 × 22 at the key) and the klump's on his cap (16 over his top) outside the clip.
        // `tucked: true` (default false) has the klump under his cap while the way plays, as in the rain, so only his
        // box must start outside the clip: for a door lower than him and the klump. (The klump lives under his cap
        // now and is seen on no way, but the first key's room for it is still asked of a way that is not tucked.) He is
        // out of sight at least 0.5 s: the one way's seconds in plus the other's seconds out, either direction, at most
        // the edge's seconds less 0.5. `open` above 0 on a key opens the door at the place, so an item `door` is
        // allowed there without a door edge.
        // `sight: true` has a way stay in sight, for a ladder he climbs where you see him: it is the hidden edge's one
        // way (a door edge's doorway would hide him) and lasts all the edge's seconds, `out` and `into` alike, so he is
        // never out of sight on the edge; its far key (the first of `out`, the last of `into`) lies on the other
        // place's point instead of outside the clip, so he steps on and off it without a jump, and the two places are
        // anchored from the same side. The clip still holds all of him. Taken from it half way, he finishes it and
        // comes back by it; the small klumps do not leave by it, and `check` M1 holds him to a way's step on it.
t.path("hammockEdge", "hammock", "script", {into: "lieDown", out: "getUp", outQuick: "getUpQuick"});
        // a passage: the way into and out of a place where he sits or lies (the nest), from a place on the ground (the
        // foot). `into` plays foot to nest, `out` nest to foot, and `outQuick` (optional) instead of `out` when he is
        // called on a run, by the alarm. Whoever sends him (the alarm, the weather, the dark, sleep, a tenth, a key)
        // plays it, and the walker counts its seconds in every walking time. It stands in for his look ahead from
        // rest; an alarm on the way in lets it finish, then plays the quick way out. A step with no pose keeps the
        // pose he rested in (`lie` by day, `sleep` by night), so give the way in's first step a pose. Refused: `seconds`
        // or `ways` on it, `scripts` on any other kind; a script that is missing, `catch` or `grill`, names a schedule,
        // `starts` or `waits`, is named by a track key or the alarm, or by two edges or roles; a step with `place`,
        // `hidden`, `lift`, `ride`, `carry` or `alarm`; a script longer than 1.5 s; a foot and a nest not at one
        // anchor (x, y and fromRight); a nest with any other edge. The atom `script:<name>` holds while it plays.
t.arc({from: [40, 0], to: [0, 0], seconds: 7 / 24, facingRight: false});
        // the keys of a rise (ease "out", the default: it slows, its last step 0.3 of its first) or a fall (ease "in":
        // from rest, steps growing 1, 2, 3 …), a key a tick from t0 (0), same pose (walk), facingRight and open (0).
        // No step passes 12 pt, so it fails the bake when seconds are too short for the distance: 53 pt out needs
        // 7 ticks, 38 pt in from rest 6. Spread it into a way's keys: out: t.arc({…}).
t.track("sail", 120, [{t: 0, place: "shipA"}, {t: 60, place: "shipB"}]);
        // loop ≤ 600 s, keys {t, place, pose, frame, facingRight, walk, by, jump, script} with t rising in 0..<loop;
        // linear between keys, and from the last back to the first. The clock starts at the scene's second 0 (the
        // app's launch or restart, a moment's run's start; an item on a schedule's track at its event's start), so a
        // key at t: 60 is a moment's 60 s. A moment's expect says what should stand at a second with {"at": 60}
        // (judged on that tick, as look --time 60 lands); {"by": 60} holds on any tick up to 60, so one whose atoms
        // hold at 0 says nothing of 60. The dear form is a never with a sight atom: it draws and asks every tick.
        // {"never": true, "from": 3.6} looks only from that second on, so a thing may show before it.
        // A step {"when": ["by:doorstep"], "wait": 2, "do": …} sends its word 2 s after its atoms held, not on the
        // tick after, whether they still hold or not.
        // {"after": 2, "within": 5} counts from step 2's word (the step's index), never from a second: to time an
        // expectation from a moment the scene reaches by itself, give it a step that waits for it and does nothing,
        // {"when": ["by:crest"], "do": "mark crest"}; `mark <name>` changes nothing (a name of 1 to 32 letters,
        // digits, - and _). A step's when may wait on what is seen ({"when": ["shown:flag"]}, the five sight atoms of
        // eyes.md), in the tool only: it is asked on each tick's frame until it holds, and stage refuses the moment.
        // carries:<thing> (not-carries:) holds while he has that one of the theme's t.carried things in his hands,
        // in the tool and the app alike; down:<thing> (not-down:) while the alarm has had him set it down, from when
        // it leaves his hands until it is in them again, never with carries: of it. A sight atom's side may be down,
        // the thing standing down (rests:down, clear:man:down), unless the theme has an item called down.
        // A start's carry (one of the theme's carried things, pose its held pose) has him hold it from the second
        // tick, so a question asked later finds him carrying it; the tool's only.
        // An item on a track moves ≤ 24 scene pixels a second, and its places all count from the same edge. pose,
        // frame, facingRight and walk are for the man.
        // frame holds one frame of the key's pose instead of the clock's (0 up to the pose's last; a routine's key
        // names the pose too, a ride's key may hold a frame of the pose a key before it named):
        //   {t: 44, place: "fish", walk: true, pose: "fish", frame: 1}
        // by and jump are a ride's only. by moves him whole scene pixels from the place, dx right and dy up, each
        // −64...64, counted in the ride's speed; a ride begins at its first key's place, so its first key moves by
        // none unless it jumps:
        //   {t: 0.5, place: "watch", by: {dx: 10, dy: 4}}
        // jump cuts: he stays where the key before had him until this key's time, then is put here, and the key names
        // the new drawing (a pose or a frame), since only a new drawing jumps. On a ride a key gives the pose and the
        // frame but does not turn him: the step's facingRight holds for the whole ride. Every key of a ride is on a tick
        // (t × 24 a whole number):
        //   {t: 1.5, place: "watch", by: {dx: 30, dy: 0}, pose: "blown", jump: true}
        // script is the routine's only: it names a script without schedules, which the key starts when he is there:
        //   {t: 86, place: "fish", walk: true, pose: "fish", script: "cast"}
t.track("run", 20, keys, {rigid: true});
        // a fourth argument {rigid: true} is a ride's only, and its keys take no jump. Only the first key's place is
        // held in the window; every other key keeps its distance from it as the places lie unclamped, so the ride
        // keeps its shape at every window height. He may be out of the window during it, under the bottom edge, and
        // is set down as after any ride when it ends.
        // lift is a rigid ride's only: his height in the air over the ground the key puts him on, 0...96 scene
        // pixels (`Caps.airHeight`), linear between keys; he is drawn that much higher and the key's spot is the
        // ground under him, where his shadow lies. The ground still moves at most a pixel a tick, and his drawn row
        // while he is in the air at most 6 a tick (`Caps.airStep`), as a fall does; his height may change as fast as
        // that too. The ground under him changes its level only on the one tick he leaves an edge (a span of one tick
        // from no height to a height), and only down: it falls away under him and his height takes the fall up, by at
        // most 96 in all in a track (`Caps.airHeight`); a landing changes no level, and a ground that rose or fell at
        // a landing, or by steps through the air, would let a ride glide up or down at 6 a tick. The ride's first and
        // last key have no height; he is in the air at
        // most 3 s at a time (`Caps.airSeconds`, from the key he leaves at to the one he lands at); and a ride step
        // whose track has a height lasts at least the track's length, so no step ends with him in the air. While he
        // is in the air nothing takes him from the ride's script: the alarm, and anything else that would let it go,
        // acts on the first tick he is on the ground again (at once in a still scene); the tick he lands on is still
        // the ride's. A drop is one tick of the ground falling, so a ride step that has one should begin on a whole
        // tick of the scene's clock (24 a second), or the fall is spread over two ticks and is refused as a ground
        // that moves faster than a pixel a tick:
        //   {t: 2.5, place: "snow", by: {dx: 4, dy: 0}, lift: 31}
const ride = t.carve("run", {places, points, table: cozy.headings("ski"), pose: "ski", facingRight: false, t0: 0, hold: 4, ahead: 6, again: 12});
        // a smooth ride baked from control points onto the rigid track "run" (written with t.track(…, {rigid: true})),
        // for a run on skis, a surf, a sled or a boat. places {name: [L, y]} are the theme's places a key may name, as
        // the points lie (L from the window's right edge, negative leftward; y up from the horizon); each key names the
        // nearest with its offset within ±64, and it fails when none is (lay one on the first point, where a ride
        // begins). points [{at: [L, y], lift, frame, mark, straight, fly}]: the curve is a centripetal Catmull–Rom
        // through each [L, y + lift]; `lift` (0…64) raises the curve over the snow at a point (a bump he rides over at
        // a pixel a tick, baked into his spot), `frame` holds that frame of the pose from this point to the next,
        // `mark` names the tick he is at the point, `straight: true` makes the stretch to the next point a line (a
        // lift's cable). `fly: {to: [L, y], ticks, top, drop, frames: [[tick, frame], …]}` makes him leave the
        // ground at this point (its lift 0) and fly: the ground under him goes straight to `to` in `ticks` ticks
        // (at most 72), a pixel a tick or slower, or stands still; `drop` is how far it falls on the tick he leaves
        // (0 off a jump whose lip is his ground, the eave's height over the snow off a roof), and his height starts
        // there (a drop needs 2 ticks at least, and a ride's drops come to 96 at most); he is drawn on a parabola from
        // where he leaves, `top` scene pixels over it at its highest, down to
        // `to`, where he lands, and the curve goes on from `to` through the next points (a next point at `to` is the
        // landing itself). His height is carried on the track's keys (`lift` above), one where his drawing changes
        // and at most 4 ticks apart; `frames` change his frame on those ticks of the flight (0 is the tick he
        // leaves), and else the drawing he leaves in, or the point's frame, holds. It fails, saying what to change,
        // where he would fall more than 6 a tick, go under the ground, or land higher than the top: the ticks and the
        // top together are the gravity. He moves exactly one point a tick on the larger axis all the
        // way, through every point; his frame is the table's entry nearest the curve's heading and its lean (v²κ
        // `ahead` ticks on, default 6, in steps where the ride's tightest is 2), held at least `hold` ticks (default
        // 4); facing left the mirrored entry, so he leans into the turn on screen either way. He leans one step from
        // 0.4 wanted, so through most of a turn, and his lean changes a step at a time (0, 1, 2, 1, 0; a point's
        // frame counts as upright). He gathers speed over his first 24 ticks from rest, so a turn there asks less
        // lean and the ride's deepest lean is left to the turns he takes at speed. He never leans against the lean
        // wanted, leans two steps only where 1.1 or more is wanted (a second drawing of two steps after one, only where
        // a step at least is wanted for all its hold), does not begin a lean from upright that is not wanted for
        // `again` ticks, holds a step of lean through a gap of upright of `again` ticks or fewer that the same lean
        // follows, comes back to a drawing he left only `again` ticks later (default 12; the one between holds), and a drawing that a point's frame would cut shorter than its hold does not start. One point
        // beside each gate makes the curve bend most there; points close together make straights and tight corners,
        // and a `straight` stretch meets the curve in a corner: round a brow with points instead. t0 (whole ticks, default 0) has him wait at the first point
        // first. Returns {seconds, the ride's end on the track's clock, for its step; feet, [L, y, lift] a tick from
        // t0 (y on the snow under the lift, in a flight the ground under him and his height apart, as the app draws
        // him), to time the spray, the tracks, his shadow or a lift's hanger to him; frames, the frame
        // his keys show a tick from t0, to time what answers his lean (look its lean up in the table); marks, {mark:
        // tick}}. A ride that needs more than 128 keys fails the bake and says how many: fewer turns, a longer hold,
        // or two rides.
t.schedule("ship", {salt: 7, slotSeconds: 3600, chance: 0.5, seconds: 120, when: {sun: "day", windBelow: 9}});
t.routine([{name: "idle", when: "always", place: "pole", pose: "gaze"}]);   // once; the first entry that holds wins
t.alarm({place: "pole", pose: "lantern", beamLayer: "beam"});
t.spots({tea: "tea", garden: ["gardenLeft", "gardenRight"], conjure: "plankFoot"});   // once, each key optional: see below
t.script("nap", [{seconds: 10, place: "hut", pose: "lie", show: ["zzz"]}, {seconds: 20, hidden: true}, {seconds: 5, hide: ["zzz"]}],
         {schedules: ["nap"]});
        // a step's frame holds one frame of its pose for the step instead of the clock's; the step names the pose:
        //   {seconds: 2, pose: "walk", frame: 1}
t.layer({name: "land", kind: "plates", cadence: 0, items: [{id: "hill", plate: "hill", anchor: {x: 250, y: 40, fromRight: true}}]});
return t.doc();                                     // the whole doc, after the rules that need all of it
cozy.hash(n); cozy.rand(n);                         // the engine's SlotHash, bit for bit: repeatable, seeded by n
cozy.manPoint("fish", 0, "front", false);           // pose, frame, "front" | "back" | "eyes", facingRight -> [x, y]
        // where the man's front hand, back hand or eyes are in that frame of his sheet, in pixels of his 23 × 22 box
        // from its top left, y down; facing left mirrored, x' = 22 − x. A prop held there touches him. Throws on a
        // pose that is not his, a frame past its last, or a point the frame does not have. The bake gives the
        // points as `COZY_MAN_POINTS`; turning them into a place's coordinates is the theme's (lighthouse: manAt).
```

## Schedules, the routine, the alarm and scripts

- **A schedule** is the theme's own event in seeded slots: in each slot of `slotSeconds` (1 s to a year) it comes
  with `chance` (0...1) and lasts `seconds` (≤ the slot), while its `when` holds. `when` is the engine's
  EventCondition, every field optional: `sun` (`day`, `night`, `low`), `clearAtMost`, `windBelow`, `windAtLeast`,
  `windAtMost`, `dry`, `months` ([1...12]), `elevationAbove`, `elevationBelow`. `kind` names it (an item's
  `schedule`, `remote event <kind>`, `shot --event <kind>`). Salt 0...1 000 000.
- **The share of the time** the theme's events are up is at most 8 %; a schedule with `windAtLeast` ≥ 9 is the
  storm's weather and is not counted. A schedule with `activity: true` is the man's own (Lighthouse's surf): a script of his
  names it, no item may be drawn by its event, and it has an 8 % of its own. `check` prints the three shares
  (`lively`). The engine does not start an activity while he is asleep, in the dark, in a storm or while Claude asks.
- **A schedule with `quiet: true`** is small still things (fireflies) and has a share of its own, at most 25 %:
  `t.schedule("flies", {salt: 21, slotSeconds: 600, chance: 1, seconds: 120, quiet: true, when: {sun: "night"}})`
  is two minutes in ten at night, 20 %. What its event draws is sprites items only, each flipbook at most 32 × 32
  scene pixels, none on a track or with the man (`followsMan`, `byMan`); at least one item names it, no script names it,
  it is never also `activity`, and its kind is none of the engine's own events (`fireworks`, `plane`, …). A
  quiet schedule counts in its own share even with `windAtLeast` ≥ 9. The engine draws it as any other schedule.
- **A scheduled item's flipbook plays once** from its event's start and then holds its last frame (say `hold: true`,
  so `check` M5 does not count it as a loop). A thing that should move through its whole event needs frames for all
  of it: two minutes at 6 a second is 720 frames, the same loop of at most 128 drawings repeated (`k % loop` in the
  draw; a book stores identical frames once).
- **The routine** is a list by priority: `{name, when, place or track, pose, facingRight}`; `when` is an atom or a
  list of atoms (`"always"` always holds) and may not ask where he stands (`at:`, `by:`). Where none holds he stays
  in the entry he is in. Every place he is sent to must be reachable from the alarm's place along the paths.
- **The alarm** is where he runs when Claude asks, the pose he lights the lantern in, and the beam layer that
  lights: the lantern is lit once he is there (`lit` holds from then until it goes out). `check` A3 wants the light
  on within 15 s from every routine place.
  - **The alarm's script.** `t.alarm` may also name scripts of the theme's, `asking` for a question (urgent too) and
    `done` for when Claude is done, one script or two; he plays it at the alarm's place instead of standing in the
    pose. Three of its steps carry a mark, `alarm: "lit" | "held" | "back"`. `lit` is the step from which the
    alarm's light is on: what he readies before it is the lantern unlit. `held` is the step he holds for as long as
    the wait lasts past a round: done's always, a question's after five minutes (`Director.sweep`); until then a
    question's round, the steps before `back`, starts over, and a pause between two lanterns is `held`'s length.
    `back` is his way out once the wait is over, in a pose of its own. The reader holds such a script to these rules,
    each refused at `alarm.asking` or `alarm.done` (or at the step): it is a script of the theme's, neither `catch`
    nor `grill`, with no schedule, no `starts`, no `waits`, and no key of a track names it; it marks exactly one step
    each, in the order lit, held, back, lit after its first step and back its last; its first step names the alarm's
    place and every step that names a place names that one, and no step is hidden, lifts or rides; the `back` step
    names a pose, shows and hides nothing and lasts at most 2 s (`Caps.alarmBack`), and the steps from `lit` up to
    `back`, `held` passed over, last at most 10 s (`Caps.alarmLitEnd`); what it shows or hides no script the alarm
    does not name shows or hides; a thing it shows that `runsItsCourse` is shown at `lit` or after, never before
    (the light may stand before him with the earlier steps' clocks held, and a course would start at every update);
    and for `asking`, such a thing's course is at most four rounds long (`Caps.aloft`). A step's mark on any other
    script is refused. With an alarm's script the beam layer may have neither ray nor lamp.
    Known limits: when the light comes on before he is there (a tab that has waited, a still scene, a way longer than
    15 s) what the steps before `lit` show stands lit at the place from the first frame, without him, as Lighthouse's lamp
    lights without him; and once the wait is over the end holds him a moment longer, at most 2 s if he had not yet
    lit it and at most 10 s (`Caps.alarmLitEnd`) if he had: he plays the steps from where he is up to `back`, passing
    over `held`, and is let go. The `back` step is the way back alone, played only when the end comes before `lit`.
- **The sending's script.** When a tab that is not in front finishes or asks, a swarm of fireflies leaves his cap for
  it. Every swarm that moves waits the lead, half a second (`LightTimeline.leadSeconds`), before it leaves, and he
  makes the send gesture, one of cozydev's own moments, as it goes. A still swarm (the scene drawn still) has no lead
  and no gesture. The gesture plays over him only where he is awake, at rest and in sight in `stand`, `look`,
  `point` or `wave`; where his hands are full, as when he fishes, a theme may name a script that frees them first:
  `t.send("sendLight")`, at most once, and on one of its steps `send: true`, the step the gesture is made over
  (Sea Railway, `Themes/sea-railway/fishing.js`: he flicks the float in, stands the rod against the post, makes the
  gesture, and takes the rod up and casts again). The reader holds it to these rules, each refused at `send` or at
  the step (`reading/SceneDocValidation.swift`, `checkSendScript`):
  - it is a script of the theme's, neither `catch` nor `grill`, with no schedule, no `starts` and no `waits`; no key of
    a track names it, and the alarm names it for neither `asking` nor `done`;
  - exactly one step has `send`, and not the first; that step is in pose `stand` and lasts at least the gesture,
    2.0 s;
  - its first step names a place and every step names that same one; no step is hidden, lifts, rides or carries;
  - the steps before the marked one last together at most the lead, 0.5 s (shorter ones are fine: the last of them
    holds until the lead is out, and the marked step takes charge on the update after it);
  - `send` on a step of any other script is refused.

  When it plays: on the update a new swarm that moves is first seen, only when the gesture cannot play over his pose,
  he stands at rest and in sight at the script's place, nothing else has him (no script, no carried thing set aside,
  no walk about to start), the alarm is not active and the scene is not still. The gesture plays over the marked
  step; the steps after it are his way back to what he was doing (the rod taken up and cast again). A swarm seen
  while the script runs starts nothing new. When it does not play (another script has him, he is on his way, the
  alarm has him, the scene is still, or the theme names no such script), the fireflies leave his cap after the lead
  without a gesture, as before. Known limits, all of the engine's and none for a theme to draw around:
  - no gesture while another script has him (a cast, a catch, a key's script);
  - a thing he sets by in the script (Sea Railway's rod against the post) changes place on one tick when the alarm
    takes him from it, when one of cozydev's own moments plays where he stands (the yawn, the welcome), on the tick
    he arrives at the script's place (a key's script there starts on the update after he is there), and when a
    sending overlaps the second of the key that reels up by more than the key's grace of 1 s
    (`reading/Director.swift`).

  The remote's `swarm <x> asking|urgent|done` and `swarm off` start and stop a swarm in the studio's window
  (`reading/theme-tools.md`); the studio (`look`, `clip` and the rest) and the app's kept frames draw no fireflies,
  so a moment with the word shows his side only: the script, the gesture and what he sets by.
- **The spots** are the places a theme gives cozydev's own doings, by `t.spots`, at most once; the call and each of
  its keys are optional. `tea` is the place where he drinks his tea, one he can walk to from the alarm's place as
  every place he is sent to is; a theme without it has him sit down where he stands. `teaFacingRight` says which way
  he faces the table at `tea` (true or false); without it he keeps the way he arrived. `rail` gives him 1...3 spots
  (`Spots.railSpots`) at a railing, `[{place, facingRight}]`, where he drinks his tea standing, with the mug in his
  hand: it needs `tea`, which is then where the table stands, and each spot is a distinct place joined to `tea` by
  walk edges alone (a door or a hidden edge would take the mug out of his hand); a spot may be the tea place itself.
  `cozy.js` refuses a rail without `tea`, one with none or more than three spots, and a repeated place; the reader
  also refuses a spot that is no place or is reached only through a door or a hidden edge, saying so by the spot.
  A rail and a table he uses are drawn from `cozy.reach` (`teaRail` 6, `starRail` 8, `teaTable` 10) and said in `spots`
  as `railTall`, `tableTall` and, for a theme that has him in `gaze`, `gazeTall`; the reader refuses any other height.
  `garden` is the ground his
  garden grows on, as its two ends, left then right: two different places counted from the same edge, the right end
  1...56 scene pixels to the right of the left one (`Spots.gardenLength`), and it may stand up to 48 rows higher
  or lower (`Spots.gardenRise`); a theme without it gets no mushrooms. `conjure` is the place where he stands to
  conjure the garden's waiting mushrooms, held to what `tea` is: a place he can walk to from the alarm's. He faces
  the side the garden lies on from there. A theme without it, or with it and no garden, has no conjuring: the
  mushrooms come up by themselves, one for each commit as it comes. The scene file holds them as `"spots": {"tea":
  "tea", "teaFacingRight": true, "rail": [{"place": "railLeft", "facingRight": true}], "garden": ["gardenLeft", "gardenRight"], "conjure": "plankFoot"}`. `cozy.js` checks the names; the reader
  checks where the garden's ends stand and that he can reach his tea and where he conjures.
- **A script** is steps `{seconds, place, pose, frame, facingRight, show, hide, hidden, lift, ride, carry}`. `catch` (a fish is
  caught) and `grill` (the conversation compacts) run from the signals and name no schedule (`grill` never cuts in on
  a script of the theme's: it starts from its first step once he is free, and ends only when its steps have gone and
  the compaction and its embers are over); any other script names
  1...4 schedules whose events start it, and lasts no longer than the shortest of them, or names none and is started
  by a key of the routine's track that names it in `script` (Lighthouse's cast: `t.script("cast", [...])` and
  `{t: 86, place: "fish", script: "cast"}`); a script nothing starts is refused. A step's `frame` holds that frame of
  its pose. A step that names a place begins
  only once he stands there, so a catch is landed at his rod however far he walked. A `hidden` step has him out of
  sight where he stands, at most 60 s, and names no place. A `lift: {from, to}` step raises his feet over where he
  stands, whole points 0...64, from `from` to `to` eased (smoothstep) over its seconds, in sight and in the step's pose
  (Lighthouse's UFO lifts him up its beam in `flail` and sets him down again); it names no place and is not hidden, waits like
  a hidden step until he is at rest, and no moment plays over him while it lasts. The klump goes up
  with him under his cap. A lift ends where the next
  step takes him: bring him down to 0 before a step that is not hidden. A `ride: "<track>"` step takes him along a
  track of at least two keys (Lighthouse's surf): he walks to its first key's place, where the step waits for him, then his
  feet follow the track for the step's seconds, linear between its keys' places as an item's would, in the step's
  pose, and the step leaves him at the key the track has reached; it names no place, is not hidden and lifts nobody,
  and its track is held to a track's speed (24 scene pixels a second), its keys' offsets counted, every key on a tick.
  `ride: ["roof0", "roof1", "roof2"]` names 2...8 tracks instead, a name may repeat, and each is held as a ride's track
  is: the event's slot picks one. Scripts that name the same schedule take turns by the slot (of all of them, sorted by
  name, the one at the slot round their count); the script's own number is the slot divided by that count, rounded
  down, and a ride step plays the track at that number round its list's length, the same number for each ride step
  of the run, so two lists of 3 and 4 tracks give twelve rounds and two rounds in a row differ in both. A script that
  waited keeps its slot's number. The tracks of one list share their ground line and their keys' times and differ only
  in his frames and his height, so what the ride shows (a shadow, a puff, trails) is one set for all: `cozy.js`
  refuses a list whose tracks last differently long. `remote event <kind> <n>` stages a given round: n is the slot, a whole number, and its round is the one that
  slot would have played.
  Only a key with `jump` puts him somewhere else at once, with the key's new drawing; `check` M1 lets exactly that
  tick through, from the key before's spot to the key's, when his pose or frame changes on it. `carry: "skis"` has
  him carry his skis while the step is in charge: he walks and runs to its place in `skiCarry`'s walk, turns in its
  `turn` and stands there in its `stand`, and a pose the step names of its own shows at rest instead (a step in `ski`
  at `layDown` walks there with them and lays them down). It is the step's alone: the next step has him as it says,
  with or without them, and a ride or a hidden step carries nothing. `carry: "skisOnBack"` is the same with his skis
  and poles on his back: `skiBack`'s walk, turn and stand, and on a way whose key is in `ladder`, `ladderCarry` at the
  way's frame. `carry: ["carryChurn", ...]` names the theme's
  carried things instead (`t.carried`, below): the first whose `when` holds as the step begins is the one he carries,
  kept for the step, in `hold` (in his arms) or `lead` (led by a hand on its bar) after its `held`; a step whose way
  passes a door or a hidden edge shows it only from when he was out of sight there, so he comes out of the door with
  it. `place: "carried"` goes to the set-down place of the thing the run carries (its `setDown`), chosen once a run
  from its first carrying step: a step with it needs a carrying step before it, only that first step's things need a
  `setDown`, and no place may be named `carried`. No step of the alarm's script carries (its script needs his hands). What a step shows plays on from the moment
  that step began, whatever a later step's wait does to the script's clock. `show` and `hide` name item ids (32 each
  at most). A schedule's script does not start while another script runs (it cuts in on a key's, or with `waits` is
  remembered until he is free) or the alarm has him, and the alarm ends it; a script with a carried thing in his
  hands the alarm sets aside instead, and a tenth's or a schedule's script waits for it (`t.carried`, below).
- **`waits: true`**: `t.script("greet", [...], {schedules: ["train"], waits: true})` makes a script that never cuts in
  on one that has him, a routine key's or another of the theme's. A schedule's event that begins meanwhile is
  remembered (the latest only), and the script starts once he is free where the event's clock stands then, skipping
  the steps whose time is past, or not at all once it is past its end. Over one of cozydev's own it starts at once,
  as every script of the theme's does; the alarm drops it, waiting or under way. Without it a schedule's script cuts
  in on a key's as before (Lighthouse's UFO). Written to the scene file only when true.
  - `catch` and `grill` do not wait: `<name> runs from the signals and does not wait`.
  - A tenth's script that waits (`{starts: "tenth", waits: true}`) carries the tenths out one thing a trip: each fresh
    tenth owes one trip, played in full from its first step once he is free (at rest at his place, or on the update
    a script or the alarm let him go, from where it left him), one after another, never restarted by a new tenth; a
    jump of several tenths at once is one trip, for the newest, and what lies under it is laid out at once when no trip
    is owed (while trips are owed every new tenth is a trip of its own), as is a rise with no fresh tenth (a new tab).
    After a grill that played its steps nothing is laid and every tenth left is carried out again. A trip lays its thing out as its first
    step that shows anything begins, so draw the pile with `laid:<n>`, not `tenths:<n>`. While a trip is owed what the
    script shows is held back, and no key's script nor one of cozydev's own starts. The alarm ends a trip before its
    set-down and it is owed again; a trip whose thing is no longer needed (the context fell) ends at once.
    A moment's `start` with `"tenths": <n>` (0 to 10, the tool's only) has n things laid from its first frame with no
    trip, as `shot --signals fish=<n>` does, so a still of the full deck needs no walk of each tenth.
- **`starts: "tenth"`**: `t.script("chop", [...], {starts: "tenth"})` makes a script the one a new tenth of the context
  starts, in the catch's stead and under the catch's rules (it waits out the alarm, is dropped under the grill or a
  schedule's script, cuts in on a key's). Without one, `catch` is the tenth's script.
  - `starts` is `"tenth"` or left out: `a script starts on "tenth", not <value>`.
  - `catch` and `grill` take no `starts`: `<name> runs from the signals and takes no starts`.
  - It names no schedule (`a script that starts on a tenth names no schedule`) and no routine key names it
    (`<name> starts on a tenth; a key starts a script that names none`); it needs neither.
  - One script starts on a tenth, a `catch` counted: `one script starts on a tenth; <a> and <b> both do`.

## Layers

Up to 16, back to front in the order given. `cadence` 0...1440; the man's layer, and a sprites layer holding a
tracked flipbook, a door, an item that follows the man or one in the alarm's light (`alarmLight`, whose urgent comes
in and pulses), are drawn every tick (cadence 1). A flipbook in a layer of
cadence n shows at most 24 / n drawings a second. `coarsens`: an engine layer may be drawn on the 2-pt grid when the
guard steps down (default true); a theme layer never is.

| kind | what it draws | params (each optional; left out is solar-clawd's value) |
|---|---|---|
| `sky` | the gradient by the sun's elevation, over the whole window | `stops: [{elevation, top, middle, horizon}]`, 1...12; `saturation` (0...2, default 1.35: how far the sky is pushed from its grey) |
| `sun` | the disc and its halftone glow | `radius` (0.5...8 sky units, default 1.9), `pitch` (the glow's finest dot pitch, 3...64 scene pixels, default 3) |
| `moon` | the disc and its halo | `radius` (0.5...8 sky units, default 2) |
| `stars` | the stars and the constellations | `cell` (8...256 scene pixels, default 37: the grid the faint stars stand in), `lineWidth` (1...64, default 1) |
| `aurora`, `clouds` | as solar-clawd's | none |
| `weather` | rain, snow, thunder | `lightning` (true; Lighthouse says false); `lands: [{from, to}, …]`, at most 8 lines the rain lands hard on and splashes (a roof, a railing, the rocks), each end an anchor `{x, y, fromRight}` like a place's but any pixel: `lands: [{from: {x: 126, y: 194, fromRight: true}, to: {x: 103, y: 194, fromRight: true}}]`. None in snow, none left of the text; `falls: "snow"` (left out, it falls as the weather says): drizzle, rain and thunder fall as snow, as thin, as thick and as heavy as the rain would, and what follows the drawn snow follows it: no rings on the sea, no splashes on the lands, no drops on his cap. The atom `wet` and the klump still follow the real weather, and the lightning still follows `lightning`; `falls: "rain"` is the other way round: real snow falls as rain in the rain's middle amount, rings the sea, splashes on the `lands` and drops on his cap, and the atom `wet` holds in snow there, for the routine, for an item and for the klump |
| `sea` | Lighthouse's sea: a strip of rippled water from the right, fading toward the middle and a few rows down into the sky, with glitter under the sun and moon | `lights: [place, …]`, 1...4 places it also glitters under |
| `beam` | the alarm's light while it is on: a lighthouse ray that sweeps about `origin` (asking, and twice as fast urgent; done stands pointing right), its flash as it turns toward you, and the lit glass | `origin` (a place, default the alarm's), `size` (the unit the ray's spread and flash are measured in, 2...512 scene pixels, default 1.95 sky units), `asking` `done` `urgent` (`#ff6c2f`, `#fff7e6`, `#f2352a`), `lamp: {at, x, y, w, h}`, a rect w × h (1...512) whose top left is x, y (−512...512, y **down**) from `at` or the origin, filled with the light while it is on, `ray` (default true; **`ray: false`** draws no ray and no flash, only the lamp, steady while asking or done and pulsing once a second while urgent: the way for a window, a porch lamp, anything that is not a lighthouse; it needs a lamp, unless the alarm names a script for the question and for done, whose own things are then the light and the layer only holds the three colours) |
| `fire` | three tongues in halftone | `at` (the fire's foot), `when` (atoms), `size` (the unit it is measured in, 2...512 scene pixels, default 1.95 sky units: the tongues stand 0.12 sizes apart, 0.3 tall, 0.13 wide), `smoke` (a smoke's params, drawn in the same layer) |
| `lights` | soft lights at places or on things a script shows, each a gaussian glow added to what lies under it (alpha 0: it brightens, never covers), with a slow breath, a condition and a fade | `lights: [{at, on, x, y, color, radius, strength, end, breath, when}]`, 1...16: `at` a place (a point) or `on` a thing (below), exactly one of them, `color` `#rrggbb` (none on the alarm's light), `radius` 4...64 scene pixels (where it has fallen to 13.5 % of its middle), `strength` 0...0.6 (the share of the colour added at the middle at the breath's top), `breath: {seconds 4...600, depth 0...1, late 0...1 (default 0)}` left out for a steady light (strength × (1 − depth × (0.5 + 0.5 cos 2π(t/seconds − late)))), `when` atoms; `fade` 0...30 s (default 4) on the layer, how long a light takes to come or go when its `when` turns, on the scene's own seconds. The layer needs its `params` and a cadence of 1 or more (at 0 it would be asked only when another layer draws, and a fade would jump). `{name: "lights", kind: "lights", cadence: 2, params: {fade: 4, lights: [{at: "doorPane", color: "#ff9938", radius: 20, strength: 0.34, breath: {seconds: 13.5, depth: 0.4, late: 0.75}, when: ["dark", "not-asleep"]}]}}`. `check` L1 fails a light whose peak (strength × luma of its colour) passes 0.6 of the alarm's asking colour's; a light on the alarm's light is the alarm's own and stands outside it |
| `smoke` | four puffs rising, blown off by the wind | `at` (where it rises from), `when`, `size` (the unit it is measured in, 2...512 scene pixels, default 1.95 sky units: it rises 5.4 sizes, its puffs 0.36 sizes across, so a chimney's thin smoke wants a size of about 6–10), `strength` (0...1, default 0.9) |
| `eventsBehind`, `eventsFront` | the sky's events (kite, balloon, plane, comet, rainbow, birds…) behind or in front; Lighthouse's own: a new theme leaves them out and has events of its own (`build.md`, "Before the first task") | `ground`: the place the flag and the maypole stand at, front layer only (default 0.72 of the width); `without`: the ground's events the layer leaves out, `"flag"` and `"maypole"`, each once, front layer only, since only it draws them (left out, it draws both; Lighthouse leaves both out) |
| `plates` | still items: plates | no params; `items` |
| `sprites` | items that play or move: flipbooks | no params; `items` |
| `man` | the man; exactly one, cadence 1 | none |

**Where a lights layer stands.** Over the plates it lights and under the man and what stands in front (the rail): a
light is added to the layers under it only. A lights layer that breathes is redrawn at its cadence, so one low in the
stack lowers the compositor's cached split while it breathes, and the plates over it are composed every frame; keep it
as high as what it lights allows. Shots, `sheet`, `check` and the references draw lights settled (each condition held
long); `look`, `clip` and `measure` fade them tick by tick, except in a moment taken from a reference or the sheet, which keeps them settled as its picture does.

**A light on a thing.** `on: "<item>"` stands a light on a hidden thing a script shows, drawn in one box (no
`count`, no `variants`), instead of at a place: it follows the thing wherever it is drawn, and is there only while the
thing is, so it has no `when` (the thing's showing is its condition). It stands at `x`, `y` from the box's top left
(both or neither, whole scene pixels), or at the box's middle without them. It comes up over the layer's `fade` from
the step that shows the thing (at once in a still frame and in the tools' settled pictures) and goes out with it on one
frame. On a thing that runs its course (`runsItsCourse`) it is whole from the thing's first frame, one light for each
thing up at once; with `end` (0...1, only there) its radius and strength fall linearly over the course to that share of
themselves, as a lantern let go grows small and far. A layer holds at most 16 slots: past them the things aloft lose
theirs, the oldest first. On a thing in the alarm's light (`alarmLight`) the light has no `color`: it shines in the
beam layer's `asking`, `done` or `urgent` for the thing's light (urgent coming in and pulsing as the lantern does), and
not before the thing is lit. `check` L1 leaves these lights out: they are the alarm's own. A lights layer with a light on
a thing is drawn every tick (cadence 1), so the light keeps up with a thing on its track and with urgent's pulse, and is
looked at with each of his frames while the alarm runs. `{on: "lantern", x: 5, y: 3, radius: 18, strength: 0.45, end: 0.3}`

An engine kind's params not in this table are refused ("unknown key"), and so is a number outside its range, by
`cozy.js` at the call and by the reader again.

**The alarm's light, for a lighthouse or for a window.** A lighthouse keeps the ray: it sweeps while Claude asks,
twice as fast when urgent, and stands pointing right once done. Anything else that lights (a hut's window, a lamp on
a post, a lantern in a hand) says `ray: false` and gives a `lamp` the size of the glass, so it glows steadily in the
alarm's colour while asking or done. Urgent, which a lighthouse tells by its faster sweep, then pulses: the lamp
swells and falls once a second, down to half its light and back, so it catches the corner of the eye (ruling R52;
a still frame shows it full). Either way, `check` A1 needs the three states to differ in about 200 scene pixels of a
still, and with a small flash or no ray that is nearly all lamp: about 200 pixels of glass must **show**, past any
bars, frames or crosses laid over it (a 15 × 15 pane, or larger where bars cross it). A2 then checks urgent's pulse.

A third way is **a thing he lights**: the alarm names a script (`asking`, `done`), and the light is the things it shows
marked `alarmLight` (a lantern he readies, lights and lets go), drawn in their own palette while asking and in their
`done` and `urgent` palettes after; the beam layer may then have neither ray nor lamp and only holds the colours. A
theme with such a script is judged by those lights, and `check` asks this of them. **A1**: each state shot a second
into its script's `held` step, in motion (he starts at the alarm's place, so the script runs from the clock's start),
differs pair by pair in about 200 scene pixels: the three palettes must read apart, and the lit thing must **show**
about 200 pixels (a 15 × 15 lantern at least, nothing laid over it). **A2**: urgent's lights, red, green and blue
summed over the boxes the things in the alarm's light are drawn at, at the whole pulse nearest a second into the
question's script's `held` step and half a pulse later, fall to 0.95 of themselves or less (the pulse takes a quarter off the light's own inks, shallower than a lamp's half); what else stands in their
layer is not counted, and no alarm's light drawn then fails. Both shoot inside `held` only when it lasts 2 s or more:
a shorter `held` is judged on the step after it, so give the lit thing a `held` of at least 2 s. **A3** wants the light on within 15 s from every routine
place as always, and notes each place from which it comes on before the script's `lit` step has begun ("the light
stands there before him"): from there what the steps before `lit` show stands lit at the alarm's place without him.

## Items

One item shows one thing at one spot. Keys (`LayerItem` in `reading/SceneDoc.swift`):

- **what**: `plate` (a plates layer), or `sprite` or `variants` (a sprites layer);
- **where**, exactly one of: `at` (a place), `anchor` (`{x, y, fromRight}`), `track`, `count`, or `variants.places`;
  plates take no track and no count;
- **when**: `schedule` (shown while that schedule's event is up, its flipbook and track run from the event's start),
  `when` (atoms, below), `hidden` (until a script shows it; it then plays from the start of that step);
- `count: {signal, from, to, max}`: copies along the line between two places. `contextTenths` lays 0...10 (no max),
  though a real agent gives 0...9: Claude Code compacts before the tenth tenth;
  `stormAmount` lays round(amount × max), max 1...64, so storm things grow in by count, never by alpha. While a
  script is still to show the counted item, its newest copy is held back (a new fish is on the line only once landed);
- `variants: {sprites: [2...8], stops: [{wind, weights, none}], slotSeconds (1...60), salt, places, mirror}`: in each
  slot one flipbook or none plays, picked by weights that follow the wind; with `places` (1...8) the slot also picks
  where, and `mirror` names those of them where it is drawn turned left for right;
- `door: "<place>"`: a flipbook that swings with the man through the door edge that starts at that place, frame 0
  shut to the last wide open;
- `byMan: true`: a hidden item whose anchor is an offset from where he is as the step that shows it begins (his left
  edge, his feet); it stays there;
- `followsMan: true`: a sprites item whose anchor is an offset from his live spot, every frame (Lighthouse's surfboard), in
  a layer drawn every tick; it is not drawn while he is out of sight (a door, a hidden edge or step). `schedule`, `when`
  and `hidden` say when it goes with him; `variants` pick what, his spot standing in for their places (so they have
  none, and no `mirror`). It is never `byMan` or a `door`: the reader refuses both.
- **`t.carried(id, {plate, held, grip, when, setDown, down})`**: a thing of the theme's he carries, drawn in his own figure at
  his frame's hand point (`cozy.holdFrame`, `cozy.leadFrame`), over him with his hand over it, in the theme's colours of
  the hour. `held` is `"arms"` (at most 12 × 12) or `"led"` (at most 16 × 14); `grip` is the plate's pixel his hand
  takes; `when` chooses among a step's names (`laid:<n>` for the tenths' things); `setDown` is the place a step with
  `place: "carried"` walks to, so the held thing lands where it then stands. Its plate is no layer item's. At most 16.
  When the alarm finds him with it in his hands he sets it down where he stands (at the end of a door, a hidden edge
  or a way he is on): `hold` 3 ticks, bent in `light` 6, `stand` 3; a led thing he lets go and stands beside 6 ticks.
  It stands with the plate's bottom row on his feet's row, in the x he held it, an arms thing behind him and a led
  one in front, drawn once, until he fetches it after the answer and the script goes on from the step that carried.
  `down` names the plate drawn while it stands there in place of `plate` (a plate of the theme's, no larger than
  `held` allows), for a thing whose held drawing does not stand.
- `playsOut: true`: an item a script shows or hides plays that script out when the script is let go before its end
  (the alarm, a script that cuts in, a storm or his sleep ending one of cozydev's own, a trip no longer needed): it
  goes on being shown and hidden on the script's clock, without him, from where it was (`shownSince`), until the
  script's time is out. One script plays out at a time; a newer let go replaces it, and a script that has him wins any
  item it shows or hides. Unmarked items, what he holds, go back at once. On an item no script shows or hides it is
  refused: `an item plays out a script that shows or hides it, and no script shows or hides "<id>"`. Written to the
  scene file only when true.
- `runsItsCourse: true`: a hidden item a script sets going that must go its way to its end (Mountain Hut's snowballs
  rolling out under the lower edge). Its `when` is read once, on the update the step that shows it begins; if it
  holds, the item is shown from that step's start to its end, whatever `when` says later and however the script ends
  (its time out, the grill let go, the alarm, a script that cuts in). Its end is its track's last key, or without a
  track its held flipbook's frames once (`hold`); it does not loop. A later step of a script that hides it ends it
  early; a showing that comes while it runs is used up, so it never starts over mid-way. Without the mark an item's
  `when` is read every frame, which Lighthouse's grill and beams need. Refused: no script shows it, not `hidden`, with
  `count`, `schedule`, `followsMan`, `byMan`, `door`, `variants` or `playsOut`, and without an end (a plate, a
  flipbook that loops without a track). Written to the scene file only when true. On a thing an alarm's script
  shows it differs: each showing that holds starts a course of its own beside those already up, so its round lets
  one go each time and up to `Caps.aloft` (4) are in the air at once, the oldest ending when one more goes; each is
  drawn on its own clock from its own let-go, and a later step that hides it takes none of them down.
- `tracks: ["up", "up2"]`: instead of `track`, the tracks a thing an alarm's script lets go takes in turn, so the
  things up at once drift their own ways: its first let-go takes the first, the next the second, and so round.
  2...`Caps.aloft` names, each a track of the theme's, all with their last key at the same time (the course's
  length, read from the first); only on a thing that `runsItsCourse` which a script the alarm names shows. Its layer
  is drawn every tick, as one with a `track`. Written to the scene file only when given.
- `alarmLight: {done, urgent}`: a thing that shows the alarm's light, as Lighthouse's lamp does: the theme draws it once and
  gives three palettes, and the engine picks. While a question is asked it is drawn in its sprite's own palette, once
  done in `done`'s, and when urgent in `urgent`'s, which comes in over urgent's 2 s and pulses once a second as a
  lamp-only beam does, but a quarter down where the lamp goes half (steady in a still frame and once the light stands after five minutes). The light is the one
  the alarm's script has from its `lit` step on; what he readies before it is drawn in its own palette. A thing in
  his hands shows the light as it is now, so a still frame says urgent at once; one he has let go keeps the light it
  had as it left his hands, whole and steady, after the answer too. Draw the paper, the ring and the flame in all
  three: the palettes are the theme's, and A1 is what holds them apart. The pulse dims only the inks whose value the
  sprite's palette and `urgent`'s differ in (the flame and the glow), so give the unlit paper and ring the very same
  value in all three palettes, and a lit ink a different one. Refused: not a sprites item with a `sprite`,
  not `hidden`, no script the alarm names shows it, with `count`, `schedule`, `door` or `variants`; a palette the
  theme lacks, or one with another number of colours than the sprite's own. Written only when given.
- `fade: {solid, gone}`: a sprites item that fades toward the text's edge. `solid` is points right of the edge from
  where it is opaque (0...512); `gone` is the share of the text's width left of the edge where it is nought
  (0...0.5); both are required, and a plate takes none. The ramp runs from `textRight - gone * textRight` (nought) to
  `textRight + solid` (opaque): at 960 wide with the text's edge at 720, `{solid: 110, gone: 0.1}` is nought at 648
  and opaque at 830; full screen with the edge at 1010 of 1512, nought at 909 and opaque at 1120. With no text edge,
  or a strip right of it narrower than 200 points (`ItemFade.leastStrip`), nothing fades: the item is drawn opaque
  the whole way, not invisible.

## Conditions

An item's `when`, an engine layer's `when` (fire, smoke), each light's `when` in a lights layer and the routine's
`when` are atoms, all of which must hold (at most 8); `not-` before any atom negates it. Written as a string or a list
of strings.

| atom | holds while |
|---|---|
| `day`, `dark` | the sun is up; the night's share is over 0.6 |
| `storm`, `wet` | a storm; drizzle, rain or thunder |
| `windAtLeast:9`, `windBelow:14` | the faded wind, in m/s 0...60, written in decimal |
| `asleep` | his sleeping hours |
| `aurora`, `fullMoon` | an aurora; a full moon |
| `compacting` | the conversation compacts (the grill) |
| `lit` | the lantern is on: asking, urgent or done, from when he lights it until it goes out |
| `pouring` | the pot is in his hand: the `pour` pose's second and third frame (so `not-pouring` draws the pot on the table) |
| `at:<place>` | he stands at that place, arrived and in sight, and is not looking ahead in `stand` to leave it (after a script, or from a place whose pose is `stand`; items and engine layers only) |
| `by:<place>` | he is at it, in sight or out of sight on a hidden step there (items and engine layers only) |
| `tenths:<n>` | the window's context shows exactly n tenths, 0...10 (a real agent gives 0...9: Claude Code compacts before the tenth tenth) |
| `laid:<n>` | exactly n of the tenths' things stand laid out: those a waiting tenth's script has set down, the context's tenths without one (not an engine layer's) |
| `always` | always |

## The signals a theme answers

The lantern (asking, urgent after two minutes, done) through the alarm and the beam; the context's tenths through
`count: {signal: "contextTenths"}`, `tenths:` and `laid:`; a compaction through `compacting` and the `grill` script; a new tenth
through the `catch` script, or the script that says `starts: "tenth"`; the storm through `storm`, the wind atoms and `stormAmount`. The tool the agent is in is
not a condition yet.

## The caps

| | cap | | cap |
|---|---|---|---|
| layers | 16 | palettes, colours a palette, stops | 32, 31, 12 |
| plates, side, shapes a plate | 64, 1024, 256 | flipbooks, side | 64, 1024 |
| drawings a flipbook, frames it plays | 128, 1440 | shapes a frame | 64 |
| **frames (drawings) in the doc** | **1536** | **shapes in the doc** | **16 384** |
| places | 96 | paths | 128 |
| tracks, keys, loop | 32, 128, 600 s | schedules | 32 |
| routine entries | 16 | scripts, steps | 16, 32 |
| items a layer, in the doc | 256, 1024 | atoms a condition | 8 |
| polygon points | 64 | line width, screen pitch | 1...64, 3...64 |
| fps | 24 | a step, a hidden or door edge | 600 s |
| a hidden step | 60 s | coordinates | ±4096 |
| events' share, activities' share, quiet share | 8 %, 8 %, 25 % | **the file** | **4 MiB, written compact** |
| lines the rain splashes on (`rainLands`) | 8 | the garden's length (`Spots.gardenLength`) | 56 |
| the garden's rise (`Spots.gardenRise`) | 48 | lights a layer | 16 |
| a quiet schedule's sprite | 32 × 32 | his height in the air on a ride (`airHeight`) | 96 |
| his height's change a tick (`airStep`) | 6 | in the air at a time (`airSeconds`) | 3 s |

`check` prints the budgets in its `INFO budget` line. This prints them for a scene file alone:

```sh
python3 -c "import json,sys,os; p=sys.argv[1]; d=json.load(open(p)); fr=sum(len(b['frames']) for b in d['sprites'].values()); sh=sum(len(x['shapes']) for x in d['plates'].values())+sum(len(f) for b in d['sprites'].values() for f in b['frames']); print(f\"layers {len(d['layers'])}/16, frames {fr}/1536, places {len(d['places'])}/96, shapes {sh}/16384, file {os.path.getsize(p)}/4194304 bytes\")" Themes/<name>/<name>.scene.json
```

## A glyph theme's free marks and light

A glyph theme (`cozy.glyphs`) is a grid of cells (3 × 3 pt unless the canvas says otherwise), each one mark in one ink. Besides the grid it may lay marks
anywhere, in points, and spread light. Every number below is what the call takes; outside it the bake refuses.

**In a cell**, `f.put(column, row, {...})`:
- `mark`: `dot`, `dash`, `bar`, `long`, `slash`, `backslash`, `lens`, `square`, `ring`, or `char` with `char`, one of
  the theme's characters ("A glyph theme's characters", below).
- `ink`; `ground` 0...1, kept to sevenths (0): the cell's ground is that share of the put's own ink, so a put's ground
  is never a colour of its own. A ground of 0 lays none: the put's mark stands on the ground the layers under it
  left, a tile's cell too, and `through` then mixes only its ink. A black cell is a black ink on `ground` 1.
  `through` 0...1, kept to sevenths (0): how much of what lies under the put shows through its mark and its ground.
- `size` 0...1 (1 left out), for every mark but the lens. A lens takes `angle` and `weight` instead and refuses `size`;
  the others refuse `angle` and `weight`.
- `angle` in radians, -2π...2π (0), counter-clockwise on screen from lying flat; kept to the nearest sixteenth of a
  half turn. `weight` 0...3 whole (1).
- `tile: true`: the cell keeps its own ground, unblended with its neighbours', inside a darker joint (false).
- `emit: true`: the cell feeds the glow with its ink (false). Its layer then needs `.emits`, below.

**A frame keeps one cell a place.** The last put, shade or light a frame gives a place is the one it keeps: a light
laid where the same frame has put a mark takes the mark's place, and a second light on a cell replaces the first.
Lay a cell's light and its feeding of the glow in one call, and keep a light's ring off the cells a mark stands in:
a ring of light laid after a flower's petals bleached them white, and a lamp's glass laid in one call and fed to the
glow in a second lost its laid light. Nothing warns of it. So a put without a ground stands on the layers under its
own, never on an earlier put of its own frame: that put is gone from the place.

**Light in a cell**, `f.light(column, row, {ink, strength, lay, glow})`: the ink times `strength` 0...1 is added to the
ink and ground under it, and the mark is left as it lies. `lay` (true) lays it on its own cell; `glow: "near"` or
`"wide"` feeds that reach of the theme's glow. A light lays or feeds, or both; neither is refused.

**The glow**, `g.glow({near, wide, haze})`, once a theme: `near: {reach, gain}` with reach 3...16 pt, `wide: {reach,
gain}` with reach 16...64 pt, gain 0...16 for both; at least one of the two; `haze` 0...1 (0), how much the light lies
on empty ground too. A light or an emitting put that feeds a reach `g.glow` does not give is refused.

**A layer's emit**, `layer.emits({strength, reach})` on a layer handle: its emitting puts' ink times `strength` 0...4,
into `"near"` or `"wide"`. A layer with an emitting put has one; a free layer has none.

**Free layers**, which hold marks by point, not by cell: `g.freeStill(name, draw)`, `g.freeLoop(name, timing, draw)`
and `g.freeClip(name, timing, draw)`, timed as the loop and the clip are, and drawn with `f.mark(x, y, {...})`, x and y
in points from the canvas's top-left (a mark whose centre is outside the canvas is left out):
- `mark`: `dot`, `lens`, `square` or `ring`; `size` in points, over 0 and up to 32.
- `ink`; `angle` in radians (0), turned to 1/256 of a turn; `alpha` 0...1 (1), kept to 1/15.
- `add: true` adds its ink to what lies under it (false). `weight` 0...7 whole (3): a lens's thickness, a dot's
  softness from 4.
- In a theme with a cloud in characters, a free layer or free grains that stand before it in the stack are hidden
  where it is written ("Light behind the written", under "A glyph theme's characters").

**Particles**, `g.particles`, gain:
- `fade: [in, out]`: each 0...1, summing to at most 1; a grain grows in over that share of its life and out over that
  share at its end.
- `tail` 1...4 whole: it is drawn at that many places within the tick, the earlier fainter.
- `along: true`: a lens turns along its path, so it takes no `angle`; only a lens does it.
- `sway: {amount, period}`: sideways to its path, `amount` 0...16 cells over `period` 0.5...120 s.
- `free: {size, sizeSpread, add, weight, glow}`: the grains lie anywhere, drawn as free marks. `size` in points, over 0
  and up to 32; `sizeSpread` 0...1 (0), each grain smaller by its own share; `add` (false); `weight` 0...7 (3);
  `glow: {strength, reach}` feeds that reach with strength 0...4. `mark` is `dot`, `lens`, `square` or `ring`; `count`
  up to 4 096 (512 otherwise); `over`, `size` and `weight` go in `free`, not beside it.

**Waves**, `g.waves`, gain `drops: {rate, life, speed, wavelength, strength}`, all five given: `rate` drops a second
over 100 × 100 cells, 0...200; `life` of a ring 0.2...4 s; `speed` 1...40 cells a second; `wavelength` 1...12 cells;
`strength` 0...8, its slope added to the waves'. A rate or a strength of 0 is no rings. One place of the water holds at
most 4 rings at once, life × rate × (the larger of 8 and speed × life + wavelength)² / 10 000, or the bake refuses.

The caps, as the reader holds them for a strip (a screen form's that count cells grow with its canvas, and its
canvas and loops are larger: "A glyph theme's forms"):

| | cap | | cap |
|---|---|---|---|
| file, head, all unpacked | 6, 1, 16 MiB | cells and free marks a frame | 8 000 |
| canvas columns, rows (density 1) | 128, 512 | stack entries | 24 |
| inks, stops an ink | 4 096, 8 | a loop, a clip | 120 s, 30 s |
| waves a field, particles a field | 16, 512 | steps in a ramp | 8 |
| free grains a field, a theme | 4 096, 8 192 | a free mark's size | 32 pt |
| free area a frame, all layers | 576 000 pt² | rings a place | 4 |

`cozy.caps` names the caps a glyph theme writes against, frozen and each the value the reader refuses at, so a theme
that sizes itself to one reads it and does not copy the number: `cellsAFrame`, `toneCellsAFrame`, `columns`, `rows`,
`particles`, `grains`, `surfaces`, `materials`, `chars`, `cloudPoints`, `cloudPointsATheme`, `charCloudPoints`,
`cloudArea` and `freeMarkPoints`. `Samples/caps-tone` reads its tone cells and its cloud's points from it.

The free area a frame is each free layer's largest frame's marks (each mark's own area) and, for a free field, its
grains × tail × size². A frame's cells and free marks count together in the 8 000.

## A glyph theme's cell and densities

Everything a glyph theme says in points is in the theme's points: at scale 1 one is a point on the screen, and the scale
grows with the window. The canvas takes three more keys, `cell`, `densities` and `ground`:
- `cell: [width, height]`, each a whole number of points 2...8 (`[3, 3]`): the cell's size, the theme's own. A cell that is
  not square counts a mark's lengths in its shorter side and holds the mark in its middle.
- `densities: [1, 1.5, ...]`: at most four, the first 1, rising, none over 4, each giving a whole number of columns
  and rows (`columns` and `rows` times the density). The canvas is the same size in points in every density; a denser
  one has more, smaller cells, drawn when the window is large enough for it. Left out, the theme has density 1 alone.
- `ground: "soft"` or `"hard"` (`"soft"`): how a cell's ground meets its neighbours'. A soft ground flows from cell to
  cell, so the grounds together are a smooth wash; a hard one keeps each cell's ground its own from edge to edge, so a
  cell is a square of one colour under its mark. It is the whole theme's choice, and a soft theme pays nothing for the
  other. With 2 pt cells a hard ground makes a cell a pixel of a painting (`build.md`, "Letters, a hard ground, fine
  grain and a flap").

The bake runs `draw` once a density, so a theme reads which one it is building from `g`, and from `f` in a frame:
`g.density`; `g.columns` and `g.rows`, that density's; `g.cell`, `{width, height}`, a cell of it in points (the canvas's
cell over the density); `g.x(column)` and `g.y(row)`, a cell's centre in points from the canvas's top-left;
`g.column(x)` and `g.row(y)`, the cell a point lies in (outside the canvas too: the call does not clamp). The frame's
`f` has the same six.

A field has two units. Its places (a particle field's `area`, a tone's start) are in **density 1's cells**, in every
density: an area of `{column: 100, row: 20, columns: 20, rows: 10}` is the same patch of the canvas whichever density
is built. Its measures (a tone's length, a grain's `velocity`, `sway`'s amount, the waves' and rings' speed and
wavelength) are in **units of 3 of the theme's points**, so a 2 pt cell does not make a grain slower. A particle field's `velocity: [0, 4]` moves its
grains 12 of the theme's points a second downward in every density and every cell. `g.cell` is the
way to turn either into the density's own cells.

## A glyph theme's forms

A glyph theme has a screen form, a strip, or both (`build.md`, "A glyph theme for the whole screen", says why the
screen comes first): `cozy.glyphs({..., canvas: {...}, screen: {...}})`, where `canvas` is the strip's canvas and
`screen` the screen's. One of them at least, or the bake refuses: "a glyph theme gives its strip's canvas (canvas), its
screen's (screen) or both".

**The screen's keys:**
- `columns` 1...768 and `rows` 1...512, in density 1's cells.
- `focus: [x, y]`, required: where the eye rests, each a share 0...1 of the canvas from its top-left. A view is
  covered by the canvas and cut so that the focus stands at the same share of the view as of the canvas; in a
  terminal's strip it stands in the middle of the core.
- `cell`, `densities` and `ground`, as the canvas's ("A glyph theme's cell and densities"); a screen that gives no
  `cell` or `ground` of its own takes the strip's. Its densities are its own.
- No `anchor`, which is the strip's ("unknown key "anchor"; the screen has columns, rows, focus, cell, densities,
  ground, tone"), and no `tone`: the key is known, and refused ("cozy.glyphs, the screen's tone: a screen form holds
  cell layers, fields and particles; free marks, tone and clouds come to it in a later version").

**A run builds one form.** The bake runs the source once a form and density, and `g` is that run's form: `g.form` is
`"strip"` or `"screen"`, and `g.focus` the screen's `[x, y]` (null in the strip's run); `g.columns`, `g.rows` and the
rest are the form's canvas in the run's density. The file holds both forms, each in its densities; a theme of the
strip alone gets the file a strip theme always had. A field's places in density 1's cells are the form's own canvas's.

**What the forms must agree on:** the name, title, author, license and version, the inks' stops (their elevations and
sides), the rim, the cell and the ground. A run that differs is refused naming it: "the screen's form differs from
the strip's in rim". Everything else (the layers, the inks, the fields, the theme's own events) is each form's own,
though a theme gains by sharing its drawing and its inks (`build.md`).

**A value is read at a source's top level.** `cozy.value(name, default)` is read by the run that calls it, and a run
given a value that no call of its own read is refused, the strip's too: a value read only inside `if (g.form ===
"screen")` stops the strip's bake with "no cozy.value call reads many; the theme's values are none". Read every value
outside `generate` or before any branch on the form, and let the form decide what is done with it.

**A screen form's caps.** The caps that count cells grow with the canvas's **area factor**, `max(1, columns × rows /
65 536)` in density 1's cells, at most 6 (768 × 512): cells and free marks a frame, the bytes of the file, of its head
and unpacked, and the particles a field. A canvas of 576 × 376 has a factor of 3.30: 26 437 cells a frame in density
1 where a strip has 8 000, and 1 692 particles a field where a strip has 512. A loop may play 300 s in a screen form
(120 s in a strip); a clip 30 s in both. `check`'s budget lines say each with the form first (`screen: cells a frame
179 of 26437`).

**What a screen form refuses yet:** a free layer, free grains, a tone layer, a cloud and the canvas's tone, each with
the reader's line: "g.freeStill("motes"): a screen form holds cell layers, fields and particles; free marks, tone and
clouds come to it in a later version". It holds cell layers (still, loop, clip and parts), fields (waves, and particles
on the grid) and the theme's own events.

**Which form a view shows.** In the app the terminal and the panel show the strip, and a window of its own (a corner,
a half, the whole screen) and the desktop's background the screen form, each when the theme has it, else the form it
has. The studio picks the same way: a window with text, and the panel, draws the strip, and any other window the
screen form (`eyes.md`, "A scene outside the terminal").

**A moment's form and text.** A moment in `moments.json` takes `"form": "strip"` or `"screen"`, the form it is drawn
and judged in, and `"textRight"`, the text's right edge in points, or `"none"` for a window without text. Without a
form a moment is drawn in the form its window shows; a command's `--form` stands before the moment's. A moment with
a form and no size is drawn where that form is shown (the strip in the panel, the screen form as the background,
neither with text); one that names a terminal's size keeps its text unless it says `"textRight": "none"`:

```json
{"name": "screen-asks", "at": "2026-06-21T13:00", "form": "screen", "textRight": "none", "sizes": ["1512x982"],
 "steps": [{"at": 2, "do": "signal asking"}], "watch": {"from": 1.5, "to": 5.5}}
```

A job (below) takes `"form"` too, before its moment's, and `rim` for a text's edge in points; a job without text is a
job whose moment, named or written in the job, says `"textRight": "none"`, or one whose window is `corner`, `half` or
`panel` (the job's own `size` or its moment's `sizes`), which have no text by themselves.

## A glyph theme's point clouds

A cloud is points in space seen through a camera, laid onto the frame beside the cells: a tree of light, a wood, a
turning thing the grid cannot draw. It is data like the rest: the bake calls `draw` once and writes the points, and the
engine moves the camera. Every number below is what the call takes; outside it the bake refuses. A theme without a
cloud pays nothing for them.

**The world** is left-handed: x to the right, y up, z away from a camera that looks along +z, in metres or whatever
unit the theme keeps (a point's step is the cloud's `unit`).

**The camera**, `g.camera({eye, look, fov, centre, motion})`, made before the layers and given to one cloud or several:
- `eye` and `look`, `[x, y, z]`, each coordinate within ±512 (a turn's `pivot` too); at least 0.25 apart; the view no steeper than 0.98 of
  straight down or up (a view straight down has no horizon to turn about).
- `fov` 10...100, in degrees over the canvas's height.
- `centre` `[x, y]` in points from the canvas's top-left, within the canvas: where `look` lands (the canvas's middle
  when left out).
- `motion`, none or one of three, each coming back to where it began, `period` in seconds kept to the nearest tick:
  `{turn: {period, pivot, reverse}}` turns the cloud about the vertical axis through `pivot` `[x, z]` (`[0, 0]`;
  `reverse` false), `period` 30 s or more; `{sway: {degrees, period}}` swings to each side of the camera as written
  about the vertical axis through `look`, `degrees` over 0 to 8, `period` 12 s or more; `{drift: {along, period}}` goes
  from the camera as written to `along` `[x, y, z]` away and back, `along` at most a tenth of the distance from `eye`
  to `look`, `period` 12 s or more. A turn goes counter-clockwise seen from above.
- A frame that stands still (the studio's `still`) shows the camera as written; a pose depends on the tick alone.

**A cloud**, `g.cloud(name, {camera, sizeAt, unit, fog, light, ambient, back, lit}, draw)`:
- `camera` from `g.camera`, and `sizeAt` 0.01...1024, the distance at which a point has its own size: both given.
- `unit` 1/4096...1/64 (1/1024), a step of a point's place; a place is within 32 767 steps of the origin.
- `fog` `[start, length]`, start 0...1024, length 0.01...1024 ([0, 1024]): the light falls with the distance past
  `start`.
- `light` `[x, y, z]`, the direction toward the light, each coordinate within ±1000 and a length of at least 0.001
  (none); `ambient` 0...1 (0), what a point facing away from it keeps.
- `back` 0...1 (1): what a point whose normal faces away from the eye keeps of its light, shining or not, with a
  `light` or without. A flat point (no normal) is spared. It is per cloud.
- `lit` 0...1 (0): how much of the theme's glow a point that does not shine takes (below). 0 reads no glow at all.
- `chars`: a material from `g.material`, or `{among, gain, dim, ground}` written in place, which makes one: the cloud
  is drawn in the theme's characters, a character a cell, and not as dots, each point in that material unless it
  names its own ("A glyph theme's characters", below).
- A cloud is the same in every density: the bake writes its points once for all of them, so a draw that reads
  `g.density` and lays other points in a denser one is refused when the file is written ("density 1.5 differs from
  density 1 in <cloud>'s frames"). A denser grid cannot be given more points.
- A cloud has at least one point, and `when` and `emits`, nothing else of a layer's: no `enter`, `exit`, `on` or
  `count`. A cloud is a still.

**A point**, `c.point(x, y, z, {ink, size, light, normal, emit})` in `draw(c)`:
- `x`, `y`, `z` in the cloud's units, kept to steps of its `unit`.
- `ink`, up to 4 095.
- `size` in points, 0.125...31.875, kept to the nearest eighth (it is drawn at `size` times `sizeAt` over its depth,
  at most 4 times its size, and never more than 32 pt across).
- `light` 0...1 (1): the point's own brightness.
- `normal` `[x, y, z]` of any length over 0: the way it faces. Without one the point is flat: the direction's light does
  not shape it and `back` spares it.
- `emit: true`: the point shines.
- `chars`, in a cloud in characters only: a material from `g.material` the point is drawn in (its cloud's when not
  given). In a cloud of dots it is refused.

**What a shining point is.** It is drawn as a light, a soft core in a halo three times its size, and feeds the glow
like an emitting cell. The cloud's shining points are written first, in the order given, so they are its first
`emitters`. A cloud with one needs `.emits({strength, reach})` (the layer's emit, above), and `.emits` without a shining
point is refused. `lit` lets that glow lie on the cloud's other points: each adds its ink times the glow's light at its
centre, times `lit`, its fog and its fade.

**What a cloud does not do.** It is added onto the frame: nothing is sorted and nothing in it hides anything, so a far
point shows through a near one. `back` is what stands in occlusion's place: a point turned away goes dim instead of
being covered. As it is per cloud, a light whose halo should drop when turned away has the halo in a cloud of its own,
with a lower `back` than its heart. A point outside the canvas is not drawn, and the fade toward the text reaches every
point: thinned and darkened as the cells are. The canvas does not scale with the window today; the cloud is drawn on it.
A cloud in characters is the one that does hide: in each cell the point nearest the eye wins, and the written hides
the light that stands before it in the stack, a cloud of dots among it (below).

**Time.** The scene's tick, 24 a second. Light mode keeps that pace; the guard's coarse level draws a cloud every
second tick.

**What the check sees.** A cloud's draw is held to the same purity as a layer's: the points it makes must not depend on
what an earlier call left. A1 to A3 read the core's cells, and a cloud's small points are not cells: a question must
show in whole cells, a cloud's lights alone do not count.

| | cap | | cap |
|---|---|---|---|
| points a cloud of dots | 32 768 | points in a theme's clouds of dots | 65 536 |
| points in a theme's clouds in characters, together (one may hold them all) | 262 144 | shining points a cloud, either kind | 32 768 |
| area, all clouds | 576 000 pt² | a point's bytes | 12 |
| materials a theme | 32 | | |

The two kinds of points are counted apart, so a theme may hold 65 536 dots and 262 144 points in characters. A dot is
drawn on the screen, each one a cost; a point in characters is gathered into its cell and only its cell is drawn. The
area counts what is drawn on the screen: each dot's size in points squared (`size²` pt²) and each shining point's,
in either kind, nine times that for its halo; a point in characters that does not shine counts nothing. It is counted
at the points' own size, not as drawn: a camera near its cloud draws up to sixteen times more, and nothing gauges
that. The stack's 24 and the 8 000 cells and free marks a frame hold as before; a cloud's points are not counted
among the 8 000.

## A glyph theme's characters

A glyph theme may draw letters: a cell's mark may be one of the theme's characters, drawn from JetBrains Mono
Regular, the font that ships with the tool. The engine has no font. The bake draws each character's images into the
file, its coverage in four levels at 8, 4, 2 and 1 pixels a point of the cell, each drawn at its own size, and the
engine draws from those at every scale and density, blending two levels between steps. A theme without characters
pays nothing for them. Whether a theme should be one of letters at all is `build.md`'s ("Letters, a hard ground,
fine grain and a flap").

**The theme's characters**, `chars` in `cozy.glyphs({..., chars})`: a string of them, in the order a cell names them,
or `true` for the standard set. One to 64, each once, counted by code point; no control character. A character the
font has no glyph for is refused with a line that names it, and nothing is ever drawn from a font of the system. The
standard set is these 64, beginning with a space:
`` .':-~=+*ox%#@0123456789v^AIlitrcseanmwMWNHKXZTLJY/\|()[]<>,;_"!``. A theme with `chars` is run twice by the bake:
the first run stops at `cozy.glyphs`, which asks for the characters' images, and the second knows them.

**How a letter sits.** The font's size is the largest at which a letter's advance fits the cell's width and the tallest
reach of printable ASCII fits its height: about 5.7 pt in a cell of 4 × 6, 6.7 in 4 × 8, 7.6 in 6 × 8. The letter is
centred across and its reach down. A character outside ASCII that reaches further is cut by its cell.

**A character as a mark.** `mark: "char"` with `char` set to one of the theme's characters, in three places:
- a put, `f.put(column, row, {mark: "char", char: "#", ink, ground, through, tile, emit})`;
- a tone's step, `{at, ink, mark: "char", char}`;
- a grid particles field, `g.particles({..., mark: "char", char})`.

A character has no size, angle or weight; it may be a tile and may emit. Refused, each with a line: a character that
is not one of the theme's (two letters in one `char` are not one), a character in a theme without `chars` (the line
says to add them), `char` beside another mark, and a free mark or free grains as a character: a letter off the grid
piles up. A put's letter stands on its own ground, a share of its own ink as any put's, or with `ground` 0 on what
lies under it; a tone's or a field's letter leaves the cell's ground as it lies.

**`g.chars`**, in a theme with characters (`undefined` in one without):
- `set`, the characters as one string; `count`; `index(ch)`, a character's place, or −1.
- `shape(ch)`: six numbers, the character's coverage averaged over the six boxes of its cell, two across and three
  down, row-major from the top-left, each divided by the largest any of the theme's characters has in that box (0
  where none has ink). The shapes are the set's: another set gives every character other numbers.
- `cover(ch)`: its coverage over the whole cell, 0...1.
- `nearest(samples, {among, keep, by})`: the character whose shape lies nearest `samples`, six numbers 0...1 for a
  cell's light in its six boxes in the same order, by squared distance, the lowest index winning a tie. `among`, a
  string of the theme's characters, limits the choice to those (all of them without it; empty is refused). `keep`, a
  character, is returned unless the nearest lies nearer than it by more than `by` (0.12), both as distances over the
  six numbers: give it the letter the cell had, and a letter changes only when its light clearly does.
- `shade(level, {among, keep, by})`: `nearest` for an even light `level` 0...1 in all six boxes, a ramp by cover.
- `wheel`: the characters by cover, rising, equal covers in the set's order. A flap turns its cells round it.

**A flap**, `g.flap(name, {every, flips, stagger, seed}, from, to)`: a clip that flips one picture of characters into
another, as a departure board does, made to be a layer's `enter` or `exit` and returned as `g.clip` returns one.
`from(f)` and `to(f)` each draw a picture with puts alone (a shade or a light in either is refused); it needs the
theme's characters.
- `every` 1...4 ticks a frame (2); `flips` 1...48 (8), the frames a cell takes to land; `stagger` 0...2 (0.6), how
  far apart the cells begin, as a share of `flips`; `seed` a whole number (1).
- Each place either picture puts a cell in begins at a frame of its own, ⌊share × stagger × flips⌋ with the share
  hashed from its column, its row and the seed, and lands `flips` frames later: before, it shows `from`'s cell, and
  from then on `to`'s. Between the two, a place that is a character in either picture goes forward round the wheel
  from its character in `from` to its character in `to` (from the wheel's first where it is another mark or none), in
  `to`'s ink, through and ground (`from`'s where `to` has none), without tile or emit: a glowing letter glows when it
  lands. A place whose two cells are equal never changes.
- It has ⌈flips × (1 + stagger)⌉ + 1 frames: 14 at the defaults, 28 ticks, a little over a second. Every frame holds
  the places of both pictures, so both count toward the cells a frame.
- In a still scene (Reduce Motion, the pause, `shot --still`) a flap is not played: the layer it leads to shows at
  once, as with any clip.

**A material**, `g.material({among, gain, dim, ground})`, in a theme with characters: what a cloud in characters
writes a surface in. It returns a handle a cloud or a point takes as `chars`; two calls that say the same give the same
handle, and a theme has at most 32.
- `among`: a string of the theme's characters, the darkest first, at least one, each once: the material's ramp. One
  character is a ramp too: every point of it writes that character, and its light is all in its ink.
- `gain` 0.01...64 (1): what a point's light is multiplied by before it picks its character.
- `dim` 0...1 (0.4): the share of its ink a dark point keeps.
- `ground`, an ink (none): the body, laid as the cell's ground in every cell one of the material's points wins, a
  space too. It is the ink as the time of day gives it and nothing else: the direction's light, the fog and `dim` do
  not touch it, the glow lies on it as on any ground, it meets its neighbours soft or hard as the canvas's `ground`
  says, and it fades toward the text as cells do. Without one the cell's ground is left as it lies.

**A cloud in characters**, `g.cloud(name, {..., chars: material}, draw)`, with each point in the cloud's material or
its own (`c.point(..., {chars: material})`):
- Each cell of the grid takes the point nearest the eye of those whose centres land in it, one point a cell however
  large it is drawn, whatever its cloud or its material, and shows `among[min(n − 1, ⌊light × n⌋)]` of its material's
  *n* characters, where `light` is the point's light as a dot of it would be lit (its own light, the direction's,
  `back`, the fog), times `gain`, held to 1/255...1 and kept to 255ths, in its ink times `dim + (1 − dim) × light`. A
  dark point takes the ramp's first character, so a ramp that begins with a space leaves a dark side empty and still
  hides what lies behind it. A cell no point lands in is left as it lies, and so is a won cell's ground where its
  material has none.
- A theme's clouds in characters are one picture: gathered together, and laid at the stack place of the first of
  them that shows and holds points in this frame; a layer after that place goes over it. With conditions on the
  clouds, that place moves with which of them shows.
- None of its points is drawn as a dot. A shining point is drawn as a light, a soft halo whatever its ink, and feeds
  the glow as any cloud's; a light that must go dark by day (a lit window) is a cloud of its own with `.when`. The
  fade toward the text, the glow's light and the checks reach its letters as they reach any cell. A still scene shows
  it in its camera's fixed view.

**Light behind the written.** A free layer, a free particles field or a cloud of dots whose place in the stack is
before the written picture's is not drawn where a point won a cell, a cell whose character is a space too; one after
it lies over, as all free light does in a theme without a cloud in characters. The edge is soft: nothing is left at
the edge of a written cell, and all of the light half a cell out from it. Cells (layers and fields in cells) are not
hidden: they keep their stack order against the written as before. The glow is still fed by what is hidden, so a
light behind a roof still lights the roof's edge. So an aurora, a sky's wash or a far mist goes before the clouds in
characters in the stack, and smoke, falling snow or a near mist after them. With conditions on the clouds the written
picture's place is the first one showing, so a free layer between two of them stands behind in one frame and over in
another; nothing refuses that.

**`shot --pixels 1`** draws a glyph theme as a screen of one pixel a point shows it (2, a Retina screen's, when not
given): the window an older or an external display gives, where a letter in a 4 × 6 cell is 4 × 6 pixels. Only `shot`
takes it, and only for a glyph theme.

| | cap | | cap |
|---|---|---|---|
| characters | 64, each once | a material's ramp (`among`) | 1 or more of the theme's |
| a material's `gain`, `dim` | 0.01...64, 0...1 | a flap's `every`, `flips`, `stagger` | 1...4, 1...48, 0...2 |

The characters' images weigh `count × width × height × 85` bytes for a cell of `width × height` pt (64 + 16 + 4 + 1
pixels a point of the cell, the four levels), written once for all densities and counted in every density's decoded
bytes: 64 characters in a 4 × 6 cell are 130 560 bytes, in an 8 × 8 one 348 160. The 64 are a cap of their own; the
images count toward the 16 MiB of a density's decoded bytes.

## A glyph theme's tone

Tone is a finer grid under the cells, drawn as a print is: each tone cell holds a tone 0...1 in a surface, and the
engine turns the tone into dots of the surface's inks against a threshold fixed to the canvas, so a gradient is a
weave of dots, not a wash. It is for what wants a painter's surface (water, mist, stone, a sky) where a mark a cell is
too coarse. A theme without a tone pays nothing for it. Every number below is what the call takes; outside it the bake
refuses.

**The canvas's tone**, `canvas: {..., tone}` in `cozy.glyphs`: 1, 2 or 4 tone cells a side of the theme's cell, each
side dividing into whole points (a 2 × 2 pt cell with a tone of 2 has a tone cell of a point). Without it every call
below is refused. `g.toneGrid` is `{columns, rows, cell}` in the density built, `null` without a tone.

**A surface**, `g.surface({ramp, dither, grain, threshold, takes, lit, gloss, emits})`, made before the layers; two
calls that say the same give the same handle, and a theme has at most 32:
- `ramp`: 2 to 8 of the theme's inks, which a tone runs through from 0 to 1. A tone that falls on one ink lays it flat.
- `dither` 0...1 (1): 1 steps from one ink to the next where the threshold says, 0 blends them.
- `grain` 0.5, 1 or 2 points (1), the threshold's texel; `threshold` `"bayer"` (an ordered weave) or `"blue"` (an
  even scatter) (`"bayer"`).
- `takes` 0...4 (0): how much of the glow's light adds to the tone, so a lantern lights the water it stands by.
  `lit`, a ramp as long as `ramp` (none), is taken instead where the tone is mostly the glow's: a warm light on a cold
  surface.
- `gloss` `{strength 0...4, tightness 1...64}` (none): a shine on a cloud's points in tone.
- `emits` `{strength over 0 to 4, reach}` (none): the surface's cells feed that reach of the glow their tone times
  the strength, in the ramp's ink. The reach must be one `g.glow` gives.

**A tone layer**, `g.toneStill(name, options, draw)`, `g.toneLoop(name, {seconds, every, ...}, draw)`,
`g.toneClip(name, {seconds, every, ...}, draw)` and `g.toneParts(name, n, options, draw)`, timed as a still, a loop, a
clip and parts are; `options` also take `step` and `lift`. The handle has `when`, `enter`, `exit`, `on`, `either` and
`follows`, and the parts a `count`; a tone layer has no `.emits` (its surfaces' `emits` feed the glow). Its `f` lays
cells with `f.tone(column, row, {surface, tone, coverage})` alone (put, shade and light are refused), on the layer's
own lattice: `f.columns`, `f.rows`, `f.cell`, `f.x`, `f.y`, `f.column` and `f.row` are in its steps.
- `surface` a handle from `g.surface`; `tone` 0...1, kept to 255 steps; `coverage` 0...1 (1), kept to 15 steps: a
  cell under 1 sinks into what lies under it in a scatter of dots, as a boulder's foot goes into water.
- `step` 1, 2 or 4 (1): each of the layer's cells is that many tone cells a side, read soft, so a far shore in steps of
  4 is calm and a near stone in steps of 1 is sharp.
- `lift: true` (false): a lift's cells are `{tone}` alone, added to the tone under them: stars, a moon, its path on
  the water. A lift lays no surface of its own.
- The last write to a place in a frame wins; a place outside the lattice is refused.

**A tone field**, `g.tone({name, from, length, surface, tones})`: the gradient field, which otherwise lays a `ramp` of
marks from the top, the left or a point over `length`, writing tone instead: `tones` 2 to 8 pairs `[at, tone]` with `at` rising, held flat
outside them and linear between. It lays full cells of step 1 over the whole scene, on past the canvas under the text.

**A cloud in tone**, `g.cloud(name, {..., tone: surface, front}, draw)`: the cloud is gathered to the tone grid as a
cloud in characters is to the cells, the point nearest the eye winning a tone cell, its tone the light it would have
as a dot plus its surface's gloss. A point is `{light, normal, tone}`, `tone` a surface of its own (the cloud's when
not given); it takes no ink, size, emit or material. `front: {points, lift, emit}` raises the last `points` it draws by
`lift` 0...1 and, with `emit: {strength 0...4, reach}`, feeds the glow by them; a cloud in tone has no `.emits` and no
shining points. A cloud is in characters or in tone, not both.

**How it lies.** The showing tone layers, fields and clouds in tone are laid in stack order into one tone grid and
drawn as one picture; where no tone cell lies the picture under it shows. The glow's `haze` lies over the toned picture
too. Toward the text the dots drop out in their own steady order, the dark between them first.

| | cap | | cap |
|---|---|---|---|
| tone cells a frame (each tone loop's and clip's largest frame, summed) | 32 000 × density² | surfaces | 32 |
| a clip in tone | 60 s | tone layers moved by a `column` or `row` follow | 15 |
| plates of tone stills and parts | 64 MiB × density² | a ramp, `lit` | 2...8 inks |

A tone still and a tone part are laid from a plate made once for the view and do not count among the tone cells a
frame; each frame of one is a plate of eight bytes a tone cell of the whole canvas. Clouds in tone count with the
clouds in characters: 262 144 points together.

## A glyph theme's numbers, follows and events

A glyph theme may move with what the engine knows, not only switch with it. Every number below is what the call
takes; outside it the bake refuses.

**The numbers**, by name, each held to its span: `worked` (the work day's hours, 0...24), `waited` (minutes the
question has waited, 0...240), `activity` (0...1, the agents' recent work, falling over 30 s and held at 0.15 while a
tab works), `moonlight` (0...1, the moon's light on the ground: its lit share, its height and the cloud cover),
`moonPhase` (0...1, new to new), `moonBearing` (−180...180°, 0 where it stands highest), `moonElevation`
(−90...90°), `weekday` (1...7, Monday 1, the work day's), and those the scene already gives: `wind`, `cover`,
`commits`, `contextTenths` and `agents`. The moon's numbers, the wind and the cover are the world's, the same in every
window.

**The agents' signals**, beside `asking`, `urgent`, `done` and `working`. A theme never learns which agent, project or
session: it reads only these conditions, numbers, counts and events.
- Conditions, in any `when` and a moment's `holds`: `failed` (the wait is a turn that failed; `done` holds then too,
  so a theme that does not ask for a failure shows it as a finish, and one that draws both writes `.when("done",
  "!failed")` for the finish), `limited` (a session rests against the usage limit), `stalled` (a session that works has
  said nothing for 10 minutes or more, read through `quiet`) and `planned` (a plan of one step or more).
- Numbers, each held to its span: `progress` (0...1, the plan's share done, worked out from its true counts),
  `quiet` (0...60, the minutes the quietest session at work has said nothing; 0 while none works) and `reset`
  (0...10 080, the minutes until the limit lets go; 10 080, a week, while no session is limited or nobody knows the
  reset, and 0 once a known reset has passed and the session still rests). The number is held to its span, so a
  known reset a week or more away reads 10 080 too, the same as one nobody knows: `in:reset:0:10079` holds for a
  known reset up to 10 079 minutes away, and `in:reset:10080:10080` for an unknown one and for a known one a week or
  more away alike.
- Counts, which a parts layer shows the first so many of with `layer.count(name)` (and which are numbers too, for
  `in:` and a follow): `sessions`, `sessionsWorking`, `sessionsAsking`, `sessionsDone` (those whose turn is over, a
  failed one too), `sessionsFailed` and `background` (tasks that run on behind a session), each 0...7; and the plan's
  `steps` and `stepsDone`, 0...12 as counts. `progress` reads the plan's true values, up to 99 steps.
- Events, which a clip plays on: `interrupted` (a turn ended by Esc or a denial), `stepDone` (a step of the plan
  done) and `resumed` (a session that rested against the limit went on).
- In a moment and through the remote: `signal failed [seconds]`, `limit <minutes>|unknown|off`, `count <name> <n>|off`
  (the sessions' counts 0...7, `steps` and `stepsDone` 0...99), `number quiet|progress|reset <value>` and
  `fire interrupted|stepDone|resumed`. `Samples/signals`, in cozydev's repository, is a board that shows each of them
  by itself, with a moment for each.

Four pieces of advice, each with its reason:
- **Show few of them at a time.** Every signal drawn at once is a dashboard, not a scene; pick the two or three the
  theme's story can carry, and let the rest go unsaid.
- **A theme is whole without the plan.** A plan is there only sometimes, and almost never from Claude Code; draw it
  as something extra that may come, never as a hole when it is missing.
- **Never draw a countdown for what is not known.** `reset` is known when the agent said it, so a dawn may come up
  toward it; a subagent's remaining time, or a reset nobody knows, is not, so draw it as a still state and never as
  a clock (`reset` is a week then, so a line over it never moves).
- **"Has not been heard from" is no fault.** A stalled session is an agent thinking or a long tool running as often
  as one that hangs; draw `stalled` calm, a dimming or a stillness, never in the alarm's colours.

**An atom**, `in:<number>:<from>:<to>` in any `when` (and in a moment's `holds`): the number lies within the span,
`from` not over `to`; `!` before it negates it. `.when("!day", "in:moonlight:0.02:1")` shows a moon only when it
lights anything.

**A follow**, `layer.follows({what, of, line, inertia})`, once a `what` a layer:
- `of`: a number's name; `{pulse: event, seconds}`, 1 at the event and falling in a line to 0 over `seconds`
  0.1...600; or `{when: [atoms]}`, 1 while they hold and 0 otherwise.
- `line`: 2 to 8 points `[at, value]`, `at` rising; the value is held flat outside them and linear between.
- `inertia` 0...600 s (0): the time the value takes to near what the line gives, so a cover follows the weather over
  20 s instead of jumping.
- `what`, and the values its line may give: `cover` a tone layer's coverage times 0...1; `lift` a lift's tone times
  0...1; `emit` a layer's or a cloud's feed to the glow times 0...4 (a tone layer's emitting surfaces, surface-wide, so
  only one layer follows emit for a surface); `light` a cloud's points' light times 0...4 and `points` the first share
  0...1 of them (not a cloud in characters); `gloss` 0...4 and `front` 0...1 (a cloud in tone, the latter with a
  front); `count` the first so many parts and `pick` that one part alone (parts only, not both, not beside `.count`);
  `column` and `row` a tone layer of step 1 moved by so many of the theme's cells, within ± the canvas's.
- A field follows the same way with `param` in place of `what`: a waves field's `live` 0...1, only by the world's
  numbers; a particles field's `count` and `velocity`.

**The events**, which a clip plays on with `.on(event)`: `commit`, `tenth`, `welcome`, `typed`, `meteor`, `newDay`,
`interrupted`, `stepDone` and `resumed`, and the theme's own. A meteor comes as the sky gives it: the showers of the
date, the night, the moonlight and the cover thin or thicken it, and `g.sky(share)` 0...1 (1), once, says how much of
the sky the scene shows. `newDay` is the work day turning, at the first work after 06:00 of a new day.
`g.event(name, {every})` makes an event of the theme's own: one moment in each slot of `every` 30...86 400 s, its
place in the slot's first half settled by the date and the name; its name is none of the engine's words.
`.on(event, {finishes: true})` on a clip with a `when` begins it only while the when holds and plays it to its end
once begun.

**Either groups**, `layer.either(group)`: of a group's members only the first whose `when` holds shows, so a lantern
lit and a lantern urgent are one picture at a time. They stand next to each other in the stack, one without `when` is
the last, and a clip is none; a cap on a frame counts the largest member, the file's every member.

## A glyph theme's jobs

The file `cozydev-theme jobs` takes is a JSON list of jobs. Each has a `name` (its folder under `--out`), a `moment`
(a name from `moments.json` or `--moments`, or a moment written in the job in `moments.json`'s form), a `draw`, and
optionally `size` (a window as a moment's `sizes` gives one: `<w>x<h>`, `full` or a named shape such as `half`, before
the moment's `sizes`), `rim` (the text's right edge in points),
`form` (`strip` or `screen`, before the moment's `form`), `region` (as `look` takes it) and `values` (over the call's,
key by key). Jobs are baked once a form and density their windows show. A key the job does not know or its `draw`
does not take is refused by name. One of each `draw`:

```json
[
  {"name": "noon", "moment": "workday", "draw": "still", "ticks": [24, 240], "values": {"worked": "6"}},
  {"name": "eye", "moment": "workday", "draw": "zoom", "time": 10, "zoom": "1500,300,200,120@4"},
  {"name": "visit", "moment": "visit", "draw": "sheet", "from": 0, "to": 6, "every": 6, "region": "layer:visit"},
  {"name": "dusk", "moment": {"name": "dusk", "at": "2026-12-21T15:30"}, "draw": "film", "from": 0, "to": 5},
  {"name": "screen", "moment": {"name": "screen", "at": "2026-06-21T13:00", "form": "screen", "textRight": "none",
    "sizes": ["1512x982"]}, "draw": "still", "times": [2]}
]
```

`still` takes `ticks` or `times` (a look each), `zoom` takes `tick` or `time` and a `zoom` box (a look with a second
ruled picture), `sheet` takes `from`, `to`, `every` and `sheets` (as `clip`), and `film` takes `from`, `to` and
`every` (one PNG a tick, as `shot --film`; with a `region`, also `region/tick-<n>.png`, one box over the whole film).
Seconds are from 0; ticks are 24 a second.

## The man's poses

`stand`, `walk`, `run`, `turn`, `look`, `gaze`, `point`, `wave`, `light`, `lantern`, `fish`, `cast`, `bite`, `land`,
`grill`, `paddle`, `surf`, `brace`, `slip`, `tumble`, `blown`, `flail`, `climb`, `roll`, `lie`, `sleep`, `sit`, `pack`,
`yawn`, `conjure`, `pour`, `cup`, `sip`, `carry`, `hurry`, `ski`, `skiCarry`, `hold`, `lead`, `skiBack`, `ladder`,
`ladderCarry`. Each has his own
drawing, baked by `cozydev-theme man`; the theme cannot add poses, and his moments (the send gesture, the greeting, the
cap's settle, his breath) are cozydev's.

Frames, which a step's or a key's `frame` holds (else the clock's: `walk` and `carry` 3 a second, `cup` 4, `run`,
`hurry`, `blown` and `flail` 6, `paddle` and `wave` 1.5, `skiCarry` and `skiBack` 3, `ladder` and `ladderCarry` 4,
the rest held at frame 0):

- **At a railing under the stars**: `gaze` 2 (0 both hands out on the railing's top at his sides, his cap tipped
  back and his eyes up and forward; 1 the same with his front hand up at a star). It expects a railing 8 tall in
  front of him, drawn over him, and is no longer binoculars to his eyes: a theme draws nothing in his hands.

- **At his rod**, both hands on it: `fish` 2 (0 standing straight, 1 leaning back behind the same grip, so one rod
  serves both), `cast` 4 (lifts, swings back, throws, follows through), `bite` 4 (leans after the float, strikes,
  waits, sinks a pixel), `land` 1 (the front hand where the
  one-handed landing had it, the back hand on the butt). His eyes are on the float; at rest in `fish` with no script
  running they wander out to sea now and then; after a cast they look ahead.
- **In a gust**, facing into the wind: `slip` 2 (heels slide, feet leave the deck), `tumble` 2 (carried out turning
  level), `blown` 3 (hanging level from the end post by both hands, the front hand on pixel (24, 17) of his box in
  every frame), `flail` 3 (the same hang from the front hand alone, on the same pixel), `climb` 4 (sinks, pulls up,
  heaves over the rail, lands in a crouch), `roll` 4 (over the rail head first, upside down, sitting, sets his cap
  right). The turned ones (`tumble`, `blown`, `flail`, `climb` 0–1, `roll` 0–1) draw their own eyes and show no agent
  face.
- **Sitting, packing and yawning**, each frame held by what has him do it. What he holds is drawn into his frames,
  in his own colours, so a theme draws none of it: `sit` 4 (0 reading, the book in his front hand and his eyes down
  on the page; 1 a leaf standing as he turns it; 2 the book on his knees and a cup lifted in his front hand; 3 the
  cup tipped at his face, his head back); he sits a pixel under his standing height with his feet on the ground, so
  a seat for him is 3 tall, and a table's near edge stands 10 or more from his middle the way he faces, clear of the book. `pack`
  3 (0 crouched over a jar that stands before him, a small light thing held over it; 1 his hand down in it; 2 both
  hands at its top, its lid on and a cloth tied over it); the jar reaches 4 past his box the way he faces. `yawn` 3
  (0 the breath in; 1 up on his toes, his front arm stretched high, his back hand to his mouth, his cap stretched
  tall; 2 sunk a little, his cap squashed), with his face `zz`, a small z and then two.
- **The tea at the railing**, drawn into his frames in his own colours, mug, steam, pot and tea alike: `pour` 4 (0
  his front hand out to the pot on the table; 1 the pot down before his chest, the mug in his other hand under its
  spout; 2 the pot tipped and the tea running; 3 his hand back at the pot on the table, the mug filled and
  steaming), held by steps, facing the table; the
  pot is his only in 1 and 2, so a theme draws its own on the table with `when: ["not-pouring"]`. The table `pour`
  expects stands behind him (in a layer under his), its top's upper row 10 over the floor and its near edge about 23
  of his box the way he faces; the pot stands on the top's far half, from 28 on, where his hand in 0 reaches toward
  it (to 25) without touching it (lighthouse: `TEA_TABLE`, and `tea` found from the pot and `pour` 0's front hand with
  `feetFor`). `cup` 2, leaning
  on a railing 6 tall with his back elbow out on its top and the mug standing on it at his front side, the two
  frames its steam's. `sip` 2 (0 the mug lifted off the rail; 1 the sip, his head over to the mug), held by steps,
  at the same railing. `carry` 2, the walk with the mug held before him, and `hurry` 2, the run with it. He keeps the
  mug from `pour` 1 until a door or a hidden edge first takes him out of sight, and is never shown setting it down:
  the reader refuses a rail whose floor (the places walk-joined to `spots.tea`) anything but the tea stands him on,
  and a way at the floor's end of a door or hidden edge with a pose other than `walk`, `turn`, `stand` or `run`.
  One of the theme's own scripts that takes him where he stands, in a pose that has no mug (a gust's `brace`, a
  lift), takes the mug on that tick.
  Whatever rests on the railing lies in the
  rows over its top, so the theme draws the railing over him.
- **Conjuring**: `conjure` 3 (0 his arms on their way out; 1 both arms out wide, his legs set apart, leaning back a
  little; 2 the same with his hands a pixel higher), his feet flat, so it does not read as `lantern`. It is his own
  script's, at the theme's `conjure` spot (0 for 0.3 s, then 1, 2, 1, 2 through the rest of 2 s, then `look` for
  1 s), and not a calm pose: nothing of cozydev's own starts from it. A theme may name it, as any pose.
- **On skis**: `ski`, each frame held by the key or the step that shows it. A theme never writes a number: it takes
  the run's frames from `cozy.headings("ski")` (`{frame, heading, lean}`, heading in degrees on the screen as drawn
  facing right, 0 straight at you, lean −2…2; facing left take the entry at (−heading, −lean)), and every other frame
  by name from `cozy.skiFrame` (`ManSki` in `reading/ManHeadings.swift`):
  - `tuck`, `air`, `land`: the bump; `push`: the pole push he starts with; `stop`: the plough he stops in. As drawn
    facing right, `air`'s skis point right, the way he faces; `airBack` is it mirrored, for a ride facing one way that
    flies the other (a key cannot turn him).
  - `liftTake`, `liftRide`, `liftLetGo`: the button lift **seen from behind**, no face and no eyes: his front hand
    takes the rod with the button at his hip, rides with the red button between his legs, and lets go, the button up
    by his shoulder. Riding he stands straight, leaning a little back. His back hand holds both poles at his side.
    The rod is drawn into the frame from the button up to `cozy.skiFrame.rodTop` (`{x, y}`, a pixel of his box as
    drawn facing right; facing left mirror it, `22 − x`), where the theme's hanger goes on to the cable.
  - `glideOff`: off the lift at the top, turned toward you again, the skis across, pointing the way he faces;
    `glideOffBack` mirrored, pointing against it.
  - `stepInToe`, `stepInHeel`, `stepOutHeel`, `stepOutToe`: the binding, a foot at a time, a boot lifted a row and
    tipped: in, the front boot toe down, then its heel pressed down as the back one tips toe down; out, the front heel
    up as his pole presses the binding free, then the back heel up as the front stands out. The skis lie under his
    boots pointing down the slope at you, as on the run straight at you; a theme's pair laid on the snow is those
    pixels.
  - `polesTake`, `polesPlant`: taking his poles from where they stand at his front hand, and setting them there.
  - `layDown`, `laid`, `pickUp`: crouched with the pair already turned down the slope, held by its tails a row over
    where the binding's skis lie; standing with his hands free (the pair laid is the theme's plate from the tick he
    lets go); half risen with it two rows up, still pointing at you.
  - `eaveSink`, `eavePop`: at an eave's edge, skis pointing at you: sunk on deep knees with his arms swung back and
    the poles trailing up past his cap; then the push off it, legs long, arms thrown out at his shoulders' height and
    the skis' tips lifting, out over the edge rather than up. His boots stand where they do on the run in `eaveSink`.
  - Tricks in the air, each with his poles in his hands; his knees come up under him and his body stays where it is
    on the run, so his boots rise and only the ride's `lift` says how high he is (held by his box, not his feet):
    `grabIn`, `grab` (the mute: skis crossed in an X in front of his legs, his front hand down on one); `spreadIn`,
    `spread` (a star: legs wide, skis pointing out, arms up and out); `spin0`, `spin45`, `spin90`, `spin135` (an air
    body with the skis under him at that heading, short toward you and away, full length across) and `spinBack0` …
    `spinBack135` (the same from behind, the back of his head for his face, the skis at 180° … 315°): played in order
    he turns one way, backwards the other; `flip45` … `flip315` (the whole of him tucked and turned in the picture's
    plane, clockwise as the numbers grow, his cap under his boots at `flip180`; played backwards it turns the other
    way); `cork0`, `cork1` (the spin's body lying on its side, the skis across his legs and out past his feet, to put
    between spin frames for a cork); `holdIn`, `hold` (the big grab: the skis steep across the front of him, tails up
    by his front shoulder in his hand). By the research's timing, hold a pose at the top for 8–12 ticks and turn at the
    ends, 2–4 ticks a step.
  - Landings, his boots on the run's point: `landDeep` (deeper than `land`, cap squashed, arms out), `landHand0`,
    `landHand1` (a hand down in the snow at his back side, leaning on it, and coming up off it), `landBack` (sitting
    back, the skis' tips up, arms thrown up and out).
  The skis, the poles, the rod and the button are drawn into his frames, so a theme draws none of them while he holds
  them: the skis red, in a ramp of their own after the cap's five inks (`ManSprites.Index.ski`,
  `ManPalette.skiInks`), the poles and the rod his face's dark. In every frame his boots stand where his feet stand in
  every pose, on his box's lowest row, so a step from one frame or pose to the next never moves his feet; the skis
  pointing at you reach up to nine rows under his box (`ManSprites.reachBelow`, which his overlay leaves room for), so
  a frame on skis may start lower than his box's top; a theme's pair at rest, on the wall or the snow, and his
  poles standing are plates copied from his frames' pixels (`HELD` in `Themes/mountain-hut/things.js`), so nothing
  changes on the tick his hand or foot hands them over; copy them again whenever his sheet is baked again. It is not a calm pose: nothing of cozydev's own starts from it.
- **With his skis**: `skiCarry`, at the walk's 3 frames a second, its frames named by `cozy.skiCarryFrame`
  (`ManSkiCarry`). `walk` and the frame after it walk with the pair under his front arm, level and tips forward, 29
  long, his hand behind his middle so he clamps it at his side [the owner: "armen han håller skidorna ska vara lite
  längre bak"], the pair a row down with his body in the second frame; `stand` stands with it; `turn` is the turn's
  step, the pair swung round end on before him, his hand on its middle, so a turn never shows it reversed; `wallTake`
  and `wallLean` stand at the wall with the pair upright against it, 28 rows from his feet's row up, leaning 3 in 31,
  his hand on it halfway up as he takes it and high as he leans it back. Held by no frame, its clock walks only
  `walk` and the frame after it (`ManSprites.cycle`). He looks where he walks while he carries it, as in `walk`. His
  feet are on his box's lowest row, as in every pose. A script step's `carry: "skis"` has him walk and stand in it
  while the step is in charge, and `carry: "skisOnBack"` in `skiBack` below.
- **With his skis and poles on his back**: `skiBack`, at the walk's 3 frames a second, its frames named by
  `cozy.skiBackFrame` (`ManSkiBack`), seen from the front: the pair's tails at his hips and its tips apart over his
  cap's sides, a V round his head, the poles inside the front side's ski and a strap across him. `walk` and the frame
  after it walk with his front hand on the strap; `stand`; `turn`, square to you. Then the hand-overs, each holding
  the pair and the poles in one place: `backTakePoles` (the pair under his front arm as `skiCarry` holds it, his back
  hand on the poles standing at his back side: `polesTake`'s poles drawn the other way, so face him the other way
  there and they land on the same pixels); `swingUp0` (the pair stood up at his front side as at the wall, the poles
  lifted in his back hand), `swingUp1` (both hands over his cap hoisting the pair and the poles behind him),
  `swingUp2` (the load settled on his back, a bob of his knees, hands at the strap); `takeDown0` (as `swingUp1`),
  `takeDown1` (as `swingUp0`); `backPlantPoles` (the pair under his arm, the poles set in the snow at his back side,
  `polesPlant`'s drawn the other way). Held by no frame, its clock walks only `walk` and the frame after it. His feet
  are on his box's lowest row in all of them.
- **On a ladder**, seen from behind as on the lift, no face and no eyes: `ladder` 4 at 4 frames a second, a hand and
  the other foot up together: his front hand over his cap as his back foot comes up; both hands at his cap's top, a
  pixel higher; the other hand and foot; and up again. His hands are on the rungs about two pixels either side of his
  middle, so a ladder's rails stand wider than that (Mountain Hut's are 8 apart). `ladderCarry` is the same climb with the load of `skiBack` over his back.
- **The klump** lives under his cap and is drawn in nothing he does but that conjuring: as his arms go out it glides
  up through the cap's top, 2 pt a tick, sits on the cap through his arms and his look, and glides back in. In rain
  or a storm it stays under. So a theme leaves no room for it beside him, at his table or on a rail; the cap's top
  needs 16 pt of clear sky over it where he conjures.
