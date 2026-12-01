// What he carries and does about the spit: the bundle of folded lanterns he brings out of the hut to the basket, and
// the script `stock` that has him do it once a round.

// The pixel of the bundle's plate his hand takes.
const BUNDLE_GRIP = {x: 11, y: 4};

// The bundle of folded lanterns, as a plate y down from its top: three folded papers, cream with a rope's shade
// between them, tied with a band of rope. The one he carries (`bundle`) and the one that lies on the basket (`stock`,
// palm.js) are two plates of this one drawing, since a layer's item may not draw a carried thing's plate.
function drawBundle(p, Tg) {
  p.box(0, 0, 12, 2, Tg.cream);
  p.box(0, 2, 12, 1, Tg.ropeShade);
  p.box(0, 3, 12, 2, Tg.cream);
  p.box(0, 5, 12, 1, Tg.ropeShade);
  p.box(0, 6, 12, 2, Tg.cream);
  p.box(4, 0, 2, 8, Tg.rope);
}

function life(ctx) {
  const {t} = ctx;
  const {Tg} = ctx.I;
  drawBundle(t.plate("bundle", "things", 12, 8), Tg);
  t.carried("bundle", {plate: "bundle", held: "arms", grip: BUNDLE_GRIP, setDown: "stockDown"});
  // Once a round (routine.js, the round's key at `stepIn`, the steps' foot): he goes up the treads to the door and in, comes out with
  // a bundle of folded lanterns in his arms, shown from when he was out of sight inside, carries it along the spit to
  // the basket at the palm's foot and lays it there, and looks at it. The carrying steps name no pose, so he walks,
  // turns and stands in the pose the bundle is held in. At `stockDown` the bundle in his arms lies on the basket's
  // own bundle (the plate `stock`, palm.js), pixel for pixel, so nothing but he changes on the tick his arms let it go.
  t.script("stock", [
    {seconds: 0.4, place: "door", pose: "stand", facingRight: true},
    {seconds: 0.4, place: "doorstep", facingRight: false, carry: ["bundle"]},
    {seconds: 0.6, place: "carried", facingRight: true, carry: ["bundle"]},
    {seconds: 0.6, place: "stockDown", pose: STOCK_POSE, facingRight: true},
    {seconds: 2.5, place: "stockDown", pose: "look", facingRight: true},
  ]);
  hammockScripts(t);
  return {crab: drawCrab(ctx), turtle: drawTurtle(ctx), shoal: drawShoal(ctx)};
}

// ---- the crab: now and then by day a ghost crab comes up out of the shallows at the near beach, scuttles sideways ----
// A horned ghost crab as it is seen side on to its way, from in front: a box of a shell, pale straw over the sand's
// own colour, two tall eyestalks with the dark eyes at their tips, its claws folded under the shell's front, four
// legs a side splayed out and down to the sand, the body held high. It runs sideways and fast, stops dead, and runs
// on, and it goes down into the shallows at the water's edge as it came. Its rows, y down, `CRAB_W` × `CRAB_H`, the last
// row its feet's and the shade under it: E eye, l stalk, L the shell's lit front edge, S shell, W claw, s its
// underside, d leg, K the shade on the sand.
const CRAB_W = 15, CRAB_H = 9;
const CRAB_ROWS = {
  stand: [
    "....E.....E....",
    "....E.....E....",
    "....l.....l....",
    "...LLLLLLLLL...",
    "..dSSSSSSSSSd..",
    ".d.SWWSSSWWS.d.",
    ".d.dsssssssd.d.",
    "d..d.......d..d",
    "d.d..KKKKK..d.d",
  ],
  // Running left: the leading legs reach out and the trailing ones gather in, then the other way, and between them
  // the legs under it as it stands.
  runOut: [
    "....E.....E....",
    "....E.....E....",
    "....l.....l....",
    "...LLLLLLLLL...",
    ".ddSSSSSSSSSd..",
    "d..SWWSSSWWSd..",
    "d..dsssssssdd..",
    "d.d........d.d.",
    "..d..KKKKK.d.d.",
  ],
  runIn: [
    "....E.....E....",
    "....E.....E....",
    "....l.....l....",
    "...LLLLLLLLL...",
    "..dSSSSSSSSSdd.",
    "..dSWWSSSWWS..d",
    "..ddsssssssd..d",
    ".d.d........d.d",
    ".d.d.KKKKK..d..",
  ],
  // Stopped, it lifts its small claw to an eyestalk and wipes it, as ghost crabs clean their eyes.
  wipe: [
    "....E.....E....",
    "....EW....E....",
    "....lW....l....",
    "...LLLLLLLLL...",
    "..dSSSSSSSSSd..",
    ".d.S..SSSWWS.d.",
    ".d.dsssssssd.d.",
    "d..d.......d..d",
    "d.d..KKKKK..d.d",
  ],
};
// Its drawings at 12 a second over the event's 16 s: the first and the last are empty. It comes up out of the sand
// eyes first, a row a drawing, its eyes stand a moment over the sand, and the rest of it comes up a row a drawing;
// it stands, runs to `crabStop`, stands there a long while and wipes an eye, runs on to `crabIn` and stands, and goes
// down as it came up, the body first and the eyes last. Whole in the event's first second and its last.
const CRAB_FPS = 12;
const CRAB_T = {eyes: 1, look: 4, up: 7, run1: 30, stop: 48, wipe: 84, wiped: 96, run2: 140, stand: 158, down: 180, eyesDown: 188, gone: 190, end: 192};
// Where it comes up, stops and goes down: its middle, from the right edge, and how many rows under the waterline its
// feet stand (negative: over it, in the shallow water at the edge, where it comes up and goes down).
const CRAB_AT = {out: [-152, -2], stop: [-188, 11], in: [-224, -2]};

function drawCrab(ctx) {
  const {t} = ctx;
  const Cr = inkSet(t, sky, "crab", [
    ["eye", pale([0.20, 0.16, 0.18], V(-170), 0, 0.6)], ["stalk", pale([0.92, 0.82, 0.62], V(-170), 0, 0.86)],
    ["lit", pale([0.98, 0.88, 0.66], V(-170), 0, 0.9)], ["shell", pale([0.86, 0.70, 0.50], V(-170), 0, 0.82)],
    ["under", pale([0.60, 0.46, 0.36], V(-170), 0, 0.72)], ["leg", pale([0.74, 0.58, 0.42], V(-170), 0, 0.78)],
    ["claw", pale([1.0, 0.94, 0.80], V(-170), 0, 0.92)], ["shadow", sand([0.66, 0.57, 0.52], V(-170))],
  ]);
  const ink = {E: Cr.eye, l: Cr.stalk, L: Cr.lit, S: Cr.shell, s: Cr.under, d: Cr.leg, W: Cr.claw, K: Cr.shadow};
  // A drawing `sink` rows down into the sand: the rows that would lie under its feet's row are not drawn. Each row
  // is drawn as runs of one ink.
  const drawing = (f, rows, sink) => {
    rows.forEach((row, r) => {
      const y = r + sink;
      if (y >= CRAB_H) return;
      let x = 0;
      while (x < CRAB_W) {
        const c = row[x];
        let e = x + 1;
        while (e < CRAB_W && row[e] === c) e++;
        if (ink[c]) f.box(x, y, e - x, 1, ink[c]);
        x = e;
      }
    });
  };
  const T = CRAB_T, R = CRAB_ROWS;
  const run = (k) => [R.runOut, R.stand, R.runIn, R.stand][k % 4];
  t.flipbook("crab", "crab", CRAB_W, CRAB_H, T.end, (k, f) => {
    if (k < T.eyes || k >= T.gone) return;
    // Up: the eyes a row a drawing to their stalks, held, then the rest a row a drawing; down the same backwards.
    if (k < T.look) return drawing(f, R.stand, CRAB_H - 1 - (k - T.eyes));
    if (k < T.up) return drawing(f, R.stand, CRAB_H - 3);
    if (k < T.up + CRAB_H - 3) return drawing(f, R.stand, CRAB_H - 4 - (k - T.up));
    if (k >= T.eyesDown) return drawing(f, R.stand, CRAB_H - 2 + (k - T.eyesDown));
    if (k >= T.down) return drawing(f, R.stand, Math.min(CRAB_H - 3, k - T.down + 1));
    if ((k >= T.run1 && k < T.stop) || (k >= T.run2 && k < T.stand)) return drawing(f, run(k), 0);
    if (k >= T.wipe && k < T.wiped) return drawing(f, R.wipe, 0);
    drawing(f, R.stand, 0);
  }, {fps: CRAB_FPS, hold: true});
  // Its places: the box's top left over the spot where its feet stand, that many rows under the waterline.
  for (const [name, [x, under]] of Object.entries(CRAB_AT)) {
    const feet = Math.floor(SHORE[0](x)) - under;
    t.place("crab" + name[0].toUpperCase() + name.slice(1), {x: -(x - (CRAB_W - 1) / 2), y: feet + CRAB_H, fromRight: true});
  }
  const s = (k) => k / CRAB_FPS;
  t.track("crab", 590, [
    {t: 0, place: "crabOut"}, {t: s(T.run1), place: "crabOut"}, {t: s(T.stop), place: "crabStop"},
    {t: s(T.run2), place: "crabStop"}, {t: s(T.stand), place: "crabIn"},
  ]);
  t.schedule("crab", {salt: 61, slotSeconds: 600, chance: 1, seconds: 16, when: {sun: "day", windBelow: 14}});
  return {id: "crab", sprite: "crab", track: "crab", schedule: "crab"};
}

// His way into and out of the hammock: the scripts of the edge from `hammockEdge` to `hammock` (routine.js), played
// whoever sends him, his round, sleep, the weather, the dark, a tenth or the lantern. Into it (`lieDown`): at the
// cloth's middle he sits on its near edge, the swinging cloth still behind him; the cloth gives under him
// (`hammockSit`, its edge over his legs); he lies back; and it sinks into a sling under him (`restSunk`, with its edge
// over him), the same drawing on the same pixels as the sunk cloth `at:hammock` shows once he is there. Out of it
// (`getUp`) is the same backwards: the sunk cloth stands in for the one `at:hammock` showed, it rises to the sat-on
// drawing as he lifts, he sits up, stands, and the swinging cloth comes back as he steps off it. Its first two steps
// name no pose, so he keeps the one he rested in: `lie` by day, `sleep` by night, his eyes shut until he sits up.
// `getUpQuick` is the same five steps in 14 ticks, for the lantern [the owner: "B blir bra!"]. Each step changes his
// pose or the cloth and never both. A cue is three ticks: long enough to be one change after the other, short enough
// that the two read as one movement.
const CUE = 3 / 24, TICK = 1 / 24;
function hammockScripts(t) {
  const sat = ["hammockSit", "hammockSitLip"], sunk = ["restSunk", "restLip"];
  const step = (seconds, pose, more) => Object.assign(pose ? {seconds, pose, facingRight: false} : {seconds, facingRight: false}, more || {});
  t.script("lieDown", [
    step(CUE, "sit", {frame: 0}),
    step(0.75, "sit", {frame: 0, show: sat, hide: ["hammock"]}),
    step(CUE, "lie"),
    step(4 * TICK, "lie", {show: sunk, hide: sat}),
  ]);
  // The way out's five steps, in seconds: the sunk cloth, the sat-on one, sitting up, standing, stepping off.
  const out = (name, s) => t.script(name, [
    step(s[0], null, {show: sunk, hide: ["hammock"]}),
    step(s[1], null, {show: sat, hide: sunk}),
    step(s[2], "sit", {frame: 0}),
    step(s[3], "stand"),
    step(s[4], "stand", {show: ["hammock"], hide: sat}),
  ]);
  out("getUp", [TICK, CUE, 0.75, CUE, 0.3]);
  out("getUpQuick", [1, 2, 6, 2, 3].map((k) => k * TICK));
}

// The pose he lays the bundle on the basket in: bent to it, his hands at its height.
const STOCK_POSE = "light";

// ---- the turtle: once an hour by day and at dusk a green turtle swims through the channel in the strip ----
// A green turtle swimming in a shallow lagoon shows little of itself: when it comes up to breathe its head breaks
// the surface, the nostrils first, and a ring spreads on the water from where it broke; as it swims on with its head
// up, the top of its shell rides awash behind it, a dark low hump with the water dark over the rest, a ripple pushed
// ahead of its neck and a small wake trailing; and it goes down head last, leaving a ring again. So it is never seen
// whole. Its book, `TURTLE_W` × `TURTLE_H`, y down: the water's surface is the row `TURTLE_WL`; it faces left, the
// way it swims, its head over the column `TURTLE_C`, where the rings spread from.
const TURTLE_W = 27, TURTLE_H = 8, TURTLE_WL = 4, TURTLE_C = 13;
// The head fully up, its rows over the surface (y down, x from its snout's column): L its lit crown and snout, h the
// head, E the eye.
const TURTLE_HEAD = [
  {y: 1, runs: [[1, 2, "L"]]},
  {y: 2, runs: [[0, 1, "L"], [1, 1, "E"], [2, 2, "h"]]},
  {y: 3, runs: [[0, 4, "h"]]},
];
// Its drawings at 12 a second over the event's 50 s; the first three and the last three are empty. The head comes up
// a row a drawing from `tip`, the first ring spreads from `ring1` a column each side every three drawings to its
// widest and then thins out to nothing; the shell comes up awash from `shell`, the middle first; it swims from
// `swim` to `stop` (its track's keys), its wake going by four drawings; then the shell goes down, the head goes down a
// row a drawing from `sink`, and the last ring spreads from `ring2` and thins out until `gone`.
const TURTLE_FPS = 12;
const TURTLE_T = {tip: 3, ring1: 4, shell: 20, swim: 50, stop: 534, sink: 549, ring2: 552, gone: 597, end: 600};
// The widest ring, in columns from its middle, and how many drawings each step of it lasts.
const RING_MAX = 12, RING_STEP = 3;
// Where it comes up and goes down: its head's column from the right edge, and the row of the water's surface there,
// rows under the horizon. Both are on the channel's own deep water, clear of the seagrass and the light's dashes.
const TURTLE_AT = {rise: [-55, 86], sink: [-190, 101]};

function drawTurtle(ctx) {
  const {t} = ctx;
  const Tu = inkSet(t, sky, "turtle", [
    ["head", pale([0.34, 0.31, 0.19], V(-90), 0, 0.62)], ["headLit", pale([0.58, 0.54, 0.34], V(-90), 0, 0.8)],
    ["eye", pale([0.10, 0.09, 0.07], V(-90), 0, 0.5)], ["shell", pale([0.30, 0.24, 0.14], V(-90), 0, 0.6)],
    ["shellLit", pale([0.50, 0.42, 0.25], V(-90), 0, 0.74)], ["under", water([0.03, 0.38, 0.52], V(-90), 0.66)],
    ["ring", water([0.84, 0.99, 0.93], V(-90), 1.16)],
  ]);
  const ink = {L: Tu.headLit, h: Tu.head, E: Tu.eye, S: Tu.shell, s: Tu.shellLit, u: Tu.under, r: Tu.ring};
  const C = TURTLE_C, WL = TURTLE_WL;
  const run = (f, x, y, w, c) => { if (w > 0 && y >= 0 && y < TURTLE_H) f.box(x, y, w, 1, ink[c]); };
  // The head `sink` rows down: only what is over the surface is drawn; under it, while it is up, the dark of its neck.
  const head = (f, sink) => {
    for (const row of TURTLE_HEAD) {
      const y = row.y + sink;
      if (y >= WL) continue;
      for (const [x, w, c] of row.runs) run(f, C - 1 + x, y, w, c);
    }
    if (sink === 0) run(f, C, WL, 3, "u");
  };
  // A ring on the water `rx` columns from its middle each way, flattened as water is seen from low over it; `thin`
  // 0 is whole, 1 and 2 keep every second and every third column, 3 every fourth on its three middle rows, 4 only
  // its two ends.
  const ring = (f, rx, thin) => {
    const ry = Math.max(0.8, rx / 5), cx = C + 0.5, cy = WL + 0.5;
    const within = (x, y, a, b) => ((x - cx) / a) ** 2 + ((y - cy) / b) ** 2 <= 1;
    for (let y = 0; y < TURTLE_H; y++) {
      let x = 0;
      const on = (xx) => {
        const px = xx + 0.5, py = y + 0.5;
        if (!within(px, py, rx + 0.5, ry + 0.5) || within(px, py, rx - 0.5, Math.max(0.3, ry - 0.5))) return false;
        if (thin === 1) return xx % 2 === 0;
        if (thin === 2) return xx % 3 === 0;
        if (thin === 3) return Math.abs(y - WL) <= 1 && xx % 4 === 1;
        if (thin === 4) return y === WL && (xx === C - rx || xx === C + rx);
        return true;
      };
      while (x < TURTLE_W) {
        if (!on(x)) { x++; continue; }
        let e = x + 1;
        while (e < TURTLE_W && on(e)) e++;
        run(f, x, y, e - x, "r");
        x = e;
      }
    }
  };
  // The ring begun at drawing `k0`, at drawing k: it spreads to its widest, then thins out; false once it is gone.
  const ringAt = (f, k, k0) => {
    if (k < k0) return;
    const step = Math.floor((k - k0) / RING_STEP), widest = RING_MAX - 2;
    if (step <= widest) return ring(f, 2 + step, 0);
    if (step - widest <= 4) ring(f, RING_MAX, step - widest);
  };
  // The shell awash, `g` 1 to 5: the dark of it under the surface from its middle out, then its top over it.
  const shell = (f, g) => {
    if (g <= 0) return;
    const half = [0, 1, 3, 4, 4, 4][g];
    run(f, 20 - half, WL, 2 * half + 1, "u");
    if (g >= 3) run(f, 18, WL + 1, 5, "u");
    if (g === 4) run(f, 18, WL - 1, 5, "S");
    if (g >= 5) { run(f, 17, WL - 1, 2, "s"); run(f, 19, WL - 1, 5, "S"); run(f, 19, WL - 2, 1, "s"); run(f, 20, WL - 2, 3, "S"); }
  };
  // Swimming: the water pushed up ahead of its neck and the two arms of its wake behind the shell, by four drawings.
  const wake = (f, w) => {
    run(f, C - 3 - (w % 2), WL, 2 + (w % 2), "r");
    run(f, C - 2, WL + 1, 3, "r");
    if (w % 2) { run(f, 25, WL - 1, 1, "r"); run(f, 26, WL - 2, 1, "r"); run(f, 24, WL + 1, 2, "r"); run(f, 26, WL + 2, 1, "r"); }
    else { run(f, 24, WL - 1, 2, "r"); run(f, 23, WL + 1, 2, "r"); run(f, 25, WL + 2, 2, "r"); }
    if (w >= 2) run(f, 25, WL, 1, "r");
  };
  const T = TURTLE_T;
  t.flipbook("turtle", "turtle", TURTLE_W, TURTLE_H, T.end, (k, f) => {
    if (k < T.tip || k >= T.gone) return;
    ringAt(f, k, T.ring1);
    ringAt(f, k, T.ring2);
    // The shell: up a step every three drawings from `shell`, down the same way before the head goes.
    const up = Math.min(5, Math.floor((k - T.shell) / 3) + 1), down = 5 - Math.floor((k - T.stop) / 3);
    shell(f, k < T.stop ? up : Math.min(5, down));
    if (k >= T.swim && k < T.stop) wake(f, Math.floor(k / 3) % 4);
    const sink = k < T.tip + 2 ? 2 - (k - T.tip) : k < T.sink ? 0 : k - T.sink + 1;
    if (sink < 3) head(f, sink);
  }, {fps: TURTLE_FPS, hold: true});
  // Its places: the box's top left, with the head's column and the surface's row where they are given.
  for (const [name, [x, under]] of Object.entries(TURTLE_AT)) {
    t.place("turtle" + name[0].toUpperCase() + name.slice(1), {x: -x + C, y: -under + TURTLE_WL, fromRight: true});
  }
  const s = (k) => k / TURTLE_FPS;
  t.track("turtle", 593, [{t: 0, place: "turtleRise"}, {t: s(T.swim), place: "turtleRise"}, {t: s(T.stop), place: "turtleSink"}]);
  t.schedule("turtle", {salt: 67, slotSeconds: 3600, chance: 1, seconds: 50, when: {elevationAbove: -6, windBelow: 14}});
  return {id: "turtle", sprite: "turtle", track: "turtle", schedule: "turtle"};
}

// ---- the shoal: now and then at night a shoal of small fish swims through the channel, and the sea-fire lights ----
// Where a shoal of fish swims through water full of sea-fire (dinoflagellates that flash when the water round them is
// stirred), each fish is a short streak of blue light, a shooting star in the water, and the water it has stirred
// keeps glowing behind the shoal for two to four seconds, dimmer in the last of it, and goes out speck by speck, so
// the shoal draws a trail that dies away behind it. Its book, `SHOAL_W` × `SHOAL_H`, y down: the shoal swims left, its lead fish `SHOAL_ROOM` columns
// in from the book's left edge, with room there to swim on as it dives at the end. In the wash's night inks: each
// fish's head the spark, its streak and the stirred water the wash's blue fire, going out in a dimmer one. Light
// comes and goes only by count:
// the fish light one by one, each stirred speck is lit once and goes out at its own age, and the shoal dives one fish
// at a time.
const SHOAL_W = 40, SHOAL_H = 7, SHOAL_ROOM = 8;
// Its drawings at 8 a second over the event's 24 s: the first four are empty; from `start` the book moves a column
// left each drawing (its track, the same 8 a second), so a lit speck stays where the water was stirred; at `fade` the
// book stops, the fish swim on into the room and dive, no more water is stirred, and the last specks go out by `end`.
// Once the fish are down (`SHOAL_DOWN` drawings after the fade) the specks go out a drawing in `SHOAL_STILL` only, so
// that the trail's dying fits the book's 64 drawings: the specks stand still then, and going out two a second is
// still speck by speck.
const SHOAL_FPS = 8;
const SHOAL_T = {start: 4, fade: 158, end: 192};
const SHOAL_DOWN = 10, SHOAL_STILL = 4;
// How long a stirred speck glows, in drawings (each speck its own: the trail is as many columns long as the longest),
// the share of its life after which it glows in the dimmer fire, the share of the stirred water that lights, the
// drawings over which the first light grows to that share, and the stretch of water (in columns) after which the
// specks' pattern repeats, so the swim is a loop of that many drawings.
const SHOAL_LIFE = [18, 32], SHOAL_DIM = 0.6, SHOAL_DENSITY = 0.3, SHOAL_RAMP = 4, SHOAL_PERIOD = 16;
// The fish: its head's column from the lead's, its row, and its phase in the loop, where it drifts a column back and
// a row aside and back again. Each fish's streak trails `SHOAL_STREAK` columns behind its head.
const SHOAL_FISH = [[0, 3, 0], [2, 1, 5], [3, 5, 11], [5, 2, 3], [6, 4, 13], [8, 3, 7]];
const SHOAL_STREAK = 3;
// Where its book's top left stands as it comes and as it stops: from the right edge, and up from the horizon; along
// the channel's own deep water (the lagoon's third band), clear of its edges, all in the strip.
const SHOAL_AT = {out: [-36, -78], in: [-36 - (SHOAL_T.fade - SHOAL_T.start), -78]};

// A number from 0 to 1 for a whole number, the same for the same one: a speck's chance and its life.
function shoalHash(a) {
  a = Math.imul(a ^ (a >>> 16), 0x45d9f3b);
  a = Math.imul(a ^ (a >>> 16), 0x45d9f3b);
  return ((a ^ (a >>> 16)) >>> 0) / 4294967296;
}

// The pixels lit in drawing k: [x, y, "s" for a fish's head, "f" for the blue fire or "d" for the fire going out].
function shoalPixels(k) {
  const T = SHOAL_T, lit = new Map();
  if (k < T.start) return [];
  const sF = T.fade - T.start, still = sF + SHOAL_DOWN;
  let s = k - T.start;
  if (s > still) s = still + SHOAL_STILL * Math.floor((s - still) / SHOAL_STILL);
  // The lead fish's column in the book, and how far it has swum since it came: the book's own moves until the fade,
  // then its own into the room.
  const lead = SHOAL_ROOM - Math.max(0, Math.min(SHOAL_ROOM, s - sF));
  const swum = Math.min(s, sF) + (SHOAL_ROOM - lead);
  for (let x = 0; x < SHOAL_W; x++) {
    // The water under column x was stirred when the lead had swum p; none after the fade began.
    const p = swum - (x - lead);
    if (p < 0 || p > swum || p > sF) continue;
    const m = ((p % SHOAL_PERIOD) + SHOAL_PERIOD) % SHOAL_PERIOD;
    const age = swum - p + Math.max(0, s - sF - (SHOAL_ROOM - lead));
    for (let y = 0; y < SHOAL_H; y++) {
      const edge = y === 0 || y === SHOAL_H - 1 ? 0.45 : 1;
      if (shoalHash(m * 131 + y * 7 + 1) >= SHOAL_DENSITY * edge * Math.min(1, (p + 1) / SHOAL_RAMP)) continue;
      const life = SHOAL_LIFE[0] + Math.floor(Math.sqrt(shoalHash(m * 37 + y * 977 + 5)) * (SHOAL_LIFE[1] - SHOAL_LIFE[0] + 1));
      if (age < life) lit.set(x + "," + y, age >= SHOAL_DIM * life ? "d" : "f");
    }
  }
  // The fish, each lit two drawings after the one before it, its streak growing behind its head; at the fade they dive
  // in the same order, the head first and the streak after it.
  SHOAL_FISH.forEach(([ox, oy, ph], j) => {
    const appear = 2 * j, dive = sF + j;
    if (s < appear || s >= dive + SHOAL_STREAK + 1) return;
    const grown = Math.min(SHOAL_STREAK, s - appear), gone = Math.max(0, s - dive);
    const x0 = lead + ox + ((s + ph) % SHOAL_PERIOD < 8 ? 0 : 1);
    const y = oy + ((s + 3 * ph) % SHOAL_PERIOD < 8 ? 0 : oy < 3 ? 1 : -1);
    if (gone === 0) lit.set(x0 + "," + y, "s");
    for (let q = Math.max(1, gone); q <= grown; q++) if (x0 + q < SHOAL_W) lit.set((x0 + q) + "," + y, "f");
  });
  const px = [];
  for (const [key, ink] of lit) {
    const [x, y] = key.split(",").map(Number);
    if (x >= 0 && x < SHOAL_W) px.push([x, y, ink]);
  }
  return px;
}

function drawShoal(ctx) {
  const {t} = ctx;
  const {Fo} = ctx.I;
  const ink = {s: Fo.spark, f: Fo.foam, d: Fo.fireDim};
  t.flipbook("shoal", "foam", SHOAL_W, SHOAL_H, SHOAL_T.end, (k, f) => {
    // Each row as runs of one ink.
    const rows = {};
    for (const [x, y, c] of shoalPixels(k)) (rows[y] = rows[y] || []).push([x, c]);
    for (const y in rows) {
      const r = rows[y].sort((a, b) => a[0] - b[0]);
      for (let q = 0; q < r.length;) {
        let e = q + 1;
        while (e < r.length && r[e][0] === r[e - 1][0] + 1 && r[e][1] === r[q][1]) e++;
        f.box(r[q][0], Number(y), r[e - 1][0] - r[q][0] + 1, 1, ink[r[q][1]]);
        q = e;
      }
    }
  }, {fps: SHOAL_FPS, hold: true});
  for (const [name, [x, y]] of Object.entries(SHOAL_AT)) {
    t.place("shoal" + name[0].toUpperCase() + name.slice(1), {x: -x, y, fromRight: true});
  }
  // The track's keys a tick after the drawings they go with: the track's next column comes on the same tick as the
  // book's next drawing, so the stirred specks stay on their water and never step aside for a tick.
  const s = (k) => k / SHOAL_FPS + 1 / 24;
  t.track("shoal", 597, [{t: 0, place: "shoalOut"}, {t: s(SHOAL_T.start), place: "shoalOut"}, {t: s(SHOAL_T.fade), place: "shoalIn"}]);
  t.schedule("shoal", {salt: 71, slotSeconds: 900, chance: 1, seconds: 24, when: {sun: "night"}});
  return {id: "shoal", sprite: "shoal", track: "shoal", schedule: "shoal"};
}
