// fyr's storm (storm.ts): from 9 m/s the sea breaks on the rocks in held drawings, whitecaps pop up and wear off it,
// leaving pale streaks from about 14 m/s and blowing spray from about 17, white lines of wind curl up over the
// lighthouse, a shark's fin now and then circles the tower, and the keeper braces on his watch on the gallery, a gust
// every so often blowing him out over the railing until he hangs on and climbs back. Nothing glows and nothing fades
// by alpha: all of it is drawn in solar-clawd's cells, the breakers in his keeper's (floor(0.13 s), 4 pt) and the
// wind on the water and in the air in half of those (floor(0.065 s), 2 pt), in flat inks [the owner, the storm's
// retake: "bara vita linjer som rör sig snabbt", "några vita punkter som sedan blir någon slags vit ljus animation
// när den slår emot"].
//
// Lengths are fyr's at s = 32, in scene pixels (1 pt). A point is written as fyr's are, dx right of the tower's
// middle and y up from the horizon; inside a frame y runs down from its top. solar-clawd's own drawing code works in
// cells with y down from where the breaker hits, and is ported as it stands, cell for cell.

// The breakers' cells and the cells of the wind on the water and in the air (storm.ts:276, 300, 346).
const STORM_CELL = Math.max(1, Math.floor(0.13 * FYR.s));
const WIND_CELL = Math.max(1, Math.floor(0.065 * FYR.s));
// solar-clawd's storm drawings change twelve times a second (storm.ts:148).
const HOLD_HZ = 12;
// A slot of the breakers, thirty twelfths (storm.ts:157).
const BREAKER_SLOT = 2.5;

// solar-clawd's smoothstep, as its GLSL has it.
function stormStep(a, b, x) {
  const t = Math.max(0, Math.min(1, (x - a) / (b - a)));
  return t * t * (3 - 2 * t);
}

// A place for a box whose top left is dx right of the tower's middle and y up from the horizon.
function stormBox(dx, y) {
  return {x: Math.round(FYR.R - dx), y: Math.round(y), fromRight: true};
}

// A frame's cells, as a map from "x,y" to an ink, laid as boxes: each row's runs of one ink, and runs that repeat on
// the rows under them merged into one taller box, so a breaker of a few hundred cells stays within a frame's 64
// shapes. `cell` is the cell's side; `ox`, `oy` where cell (0, 0)'s top left lies in the frame.
function layCells(f, cells, cell, ox, oy) {
  const rows = new Map();
  for (const [key, ink] of cells) {
    const [x, y] = key.split(",").map(Number);
    if (!rows.has(y)) rows.set(y, []);
    rows.get(y).push([x, ink]);
  }
  const runsOf = (list) => {
    list.sort((a, b) => a[0] - b[0]);
    const runs = [];
    for (const [x, ink] of list) {
      const last = runs[runs.length - 1];
      if (last && last.ink === ink && last.x1 === x) last.x1 = x + 1;
      else runs.push({x0: x, x1: x + 1, ink});
    }
    return runs;
  };
  const ys = [...rows.keys()].sort((a, b) => a - b);
  // Open boxes, by "x0,x1,ink", grown down while the next row has the same run.
  let open = new Map();
  const boxes = [];
  for (const y of ys) {
    const next = new Map();
    for (const run of runsOf(rows.get(y))) {
      const key = run.x0 + "," + run.x1 + "," + run.ink;
      const box = open.get(key);
      if (box && box.y1 === y) {
        box.y1 = y + 1;
        next.set(key, box);
      } else {
        const fresh = {x0: run.x0, x1: run.x1, y0: y, y1: y + 1, ink: run.ink};
        boxes.push(fresh);
        next.set(key, fresh);
      }
    }
    open = next;
  }
  for (const b of boxes) f.box(ox + b.x0 * cell, oy + b.y0 * cell, (b.x1 - b.x0) * cell, (b.y1 - b.y0) * cell, b.ink);
  return boxes.length;
}

// --- The palette ---------------------------------------------------------------------------------------------------

// The storm's inks (storm.ts:282-285, 141-143, 307, 330, 367): 1 the key line, lifted indigo; 2 the sea's dark body,
// 3 its lighter face, 4 the dark under a curl, each toned and darkened by the night; 5 foam, the paper's cream lifted
// and darkened; 6 foam's shade, toward the blue; 7 a streak, foam at 0.55 over the water; 8 the fin's key at 0.55
// over the water, 9 its grey-blue at 0.95, 10 the foam where it cuts the water, at 0.6. The water under the streaks
// and the fin is fyr's sea a little under the horizon (sea.ts:62).
function stormPalette(t) {
  const {mix, scale, tone, lift, dark, night, at} = sky;
  t.palette("storm", sky.stops((e) => {
    const d = dark(e);
    const foam = scale(lift(INK.cream, e), d);
    const blue = scale(tone(INK.blue, e), d);
    const water = mix(scale(at(e, 0.64), 0.8), scale(tone(mix(INK.blue, INK.indigo, 0.5), e), 1 - 0.7 * night(e)), 0.45);
    const keyInk = lift(INK.indigo, e);
    return [
      keyInk,
      scale(tone(mix(INK.blue, INK.indigo, 0.8), e), d),
      blue,
      scale(tone(INK.indigo, e), d),
      foam,
      mix(foam, blue, 0.3),
      mix(foam, water, 0.45),
      mix(water, keyInk, 0.55),
      mix(water, scale(lift(mix(INK.indigo, INK.cream, 0.4), e), d), 0.95),
      mix(water, foam, 0.6),
    ];
  }));
}

// --- The breakers ----------------------------------------------------------------------------------------------------

// What a breaker of `kind` draws in cell q from where it hits (y down, cell middles), `i` twelfths into it, of `size`,
// for slot `n`: 0 nothing, else the palette's ink (1 the key line, 2 the sea's dark body, 3 its lighter face, 4 the dark
// under a curl, 5 foam, 6 foam's shade). solar-clawd's smashCell (storm.ts:206-267) as it stands, the tower to the
// right (its dir 1); the breakers right of the tower are this drawing mirrored (their places in `mirror`), so each
// rears toward the rock. A dark hump rolls in a cell a drawing; a smash rears against the rock and throws up a sheet of
// foam, balls of foam at its foot; a curl stands up, its lip curling over toward the rock, and is thrown down into
// balls of foam; a curl that smashes throws up the sheet as well. Sheet and balls break up drifting east and up, drops
// fall on parabolas, the balls wear to flakes and pop, foam runs down the rock and a ragged rest wears through.
function smashCell(q, i, size, n, kind) {
  const cellRand = (k) => cozy.rand(Math.trunc(q[0]) * 7919 + Math.trunc(q[1]) * 104729 + k * 31);
  const rand = (k) => cozy.rand(k);
  const m = q;
  if (i < 6 || (kind === 1 && i < 8)) {
    const rear = i >= 6;
    const x = rear ? -2 : i - 8;
    const d = (m[0] - x) / (rear ? 3.5 : m[0] > x ? 5 - 0.5 * i : 5);
    const h = (rear ? 4.5 : 2 + 0.25 * i) * size * (1 - d * d);
    if (m[1] > 0 || -m[1] > h) return 0;
    return -m[1] > h - (rear ? 2 : 1) && (rear || cellRand(n + 3 + Math.floor(i / 2)) > 0.25) ? 5 : 2;
  }
  if (kind !== 1 && i < 11) {
    const H = 6 * size;
    const d = (m[0] + 1) / (m[0] < -1 ? 7 : 1.5);
    const h = H * (1 - d * d);
    const R = size * (i < 8 ? 1.8 : 2.6);
    const v = [m[0] - (i === 10 ? 1.5 : 0.5), m[1] - (R - H + (i === 10 ? 1.5 : 0))];
    const a = Math.atan2(-v[1], v[0]);
    const r = Math.hypot(v[0], v[1]);
    const isArc = a > -1.2 && a < 2.4;
    if (isArc && r < R && r > R - 1.3 && (i < 10 || cellRand(n + 9) < 0.6)) return v[1] > 0 ? 6 : 5;
    if (isArc && r >= R && r < R + 0.9) return 1;
    if (r < R - 1.3 && m[0] > -0.5) return 4;
    if (m[1] > 0 || -m[1] > h) return 0;
    return -m[1] > h - 1 ? 1 : m[0] > -3 ? 3 : 2;
  }
  const s = i - (kind === 1 ? 8 : 11);
  const j = Math.floor(Math.max(s - 2, 0) / 2);
  if (s >= 16) {
    const r = Math.floor((s - 16) / 2);
    if ((m[0] === 1.5 && m[1] > -3 && m[1] < -2 + r) || (r > 0 && m[0] === 3.5 && m[1] > -2 && m[1] < -1 + r)) return 5;
    return m[1] === -0.5 && m[0] > -7 && m[0] < 1 && cellRand(n) > 0.25 + 0.2 * r ? 6 : 0;
  }
  if (j < 4) {
    // The sheet, a crescent over the hit.
    const v = [q[0] - (-1.5 + (s < 2 ? 0.5 * s : 1.2 + 0.6 * j)), q[1]];
    const R = size * (s < 2 ? 4.5 + 3.5 * s : 9 + 0.5 * j);
    const a = Math.atan2(-v[1], v[0]);
    const len = Math.hypot(v[0], v[1]);
    if (kind !== 0 && a > 0.25 && a < 2.6 && len < R && len > R - 0.5 - (1.6 * (a - 0.25)) / 2.35 &&
        cellRand(n + 1) < (s < 2 ? 1 : 0.8 - 0.23 * j)) return 5;
    // Drops, thrown up east and falling back.
    const e = 0.4 + 0.2 * j;
    for (let k = 0; k < 9; k++) {
      const drop = [
        Math.floor((rand(n * 23 + 17 + k) * 1.4 - 0.2) * 6 * e) + 0.5,
        Math.floor(-2 - (4 + 4 * rand(n * 23 + 7 + k)) * e + 6 * e * e) + 0.5,
      ];
      if (s >= 2 && drop[1] < 0 && q[0] === drop[0] && q[1] === drop[1]) return 5;
    }
  }
  // The balls of foam at its foot.
  const grow = s < 2 ? 0.55 + 0.35 * s : 1 - 0.1 * j;
  const balls = [[-2, 0, 2.2], [1, -1, 2.6], [3.5, 0, 1.8], [-4, 0.3, 1.6], [0, -2.5, 2], [2.5, -3.5, 1.5]];
  for (let b = 0; b < 6; b++) {
    const [bx, by, bz] = balls[b];
    const v = [q[0] - bx * size - 0.4 * j * (1 + 0.2 * b), q[1] - by * size + 0.4 * j * (1 + 0.2 * b)];
    const R = bz * size * grow;
    if (Math.hypot(v[0], v[1]) < R && cellRand(n + 2 + b) < (s < 2 ? 1 : 0.85 - 0.13 * j)) return v[1] > 0.3 * R ? 6 : 5;
  }
  return 0;
}

// The breakers' box, in its cells: 14 either side of the hit, 16 over it and one under (storm.ts:278-281).
const BREAKER_HALF = 14, BREAKER_UP = 16;

// The three breakers as flipbooks of their twelfths (storm.ts:155-286): the curl, the smash and the curl that smashes,
// 30, 29 and 28 of them (2.5, 2.42 and 2.33 s), so each fits the 2.5 s slot and no two loop alike (M5). solar-clawd's
// size goes from 0.7 at 9 m/s to 1 from 20 with the slot's wind; a flipbook has one size, so each kind has the size of
// the wind it mostly comes in [mitt]: the smash, mostly at 9 m/s, 0.8; the curl 0.85; the curl that smashes, mostly
// from 20, 0.95. Each draws one slot of solar-clawd's, its cells torn out by that slot's own chances.
function stormBreakers(t) {
  const c = STORM_CELL;
  const W = 2 * BREAKER_HALF * c, H = (BREAKER_UP + 1) * c;
  const kinds = [
    {name: "breakerCurl", kind: 0, frames: 30, size: 0.85, n: 4127},
    {name: "breakerSmash", kind: 1, frames: 29, size: 0.8, n: 5381},
    {name: "breakerCurlSmash", kind: 2, frames: 28, size: 0.95, n: 7019},
  ];
  for (const k of kinds) {
    t.flipbook(k.name, "storm", W, H, k.frames, (i, f) => {
      const cells = new Map();
      for (let cy = -BREAKER_UP; cy <= 0; cy++) {
        for (let cx = -BREAKER_HALF; cx < BREAKER_HALF; cx++) {
          const ink = smashCell([cx + 0.5, cy + 0.5], i, k.size, k.n, k.kind);
          if (ink > 0) cells.set(cx + "," + cy, ink);
        }
      }
      layCells(f, cells, c, BREAKER_HALF * c, BREAKER_UP * c);
    }, {fps: HOLD_HZ});
  }
  // Where they hit: on the rocks left and right of the tower and near its foot, -2, -1.2, 1.3 and 2.1 s from its
  // middle, 0.15 s under the horizon (storm.ts:187, 277); a place is the box's top left.
  const hitBelow = Math.round(0.15 * FYR.s);
  const places = [["breakerFarLeft", -2], ["breakerLeft", -1.2], ["breakerRight", 1.3], ["breakerFarRight", 2.1]];
  for (const [name, off] of places) t.place(name, stormBox(off * FYR.s - BREAKER_HALF * c, BREAKER_UP * c - hitBelow));
  // One breaker or none a slot, at one of the four (storm.ts:164-169): a breaker in half the slots at 9 m/s and in
  // every slot from 20, mostly smashes at 9 and mostly curls from 20 (the brief's stops). solar-clawd also scales the
  // chance by how far the storm is up and lets a breaker play on while the next slots roll none; here a slot that
  // rolls none shows nothing [mitt].
  return {
    id: "breaker", when: ["storm"],
    variants: {
      sprites: kinds.map((k) => k.name),
      stops: [{wind: 9, weights: [0.3, 0.6, 0.1], none: 1}, {wind: 20, weights: [0.35, 0.25, 0.4], none: 0}],
      slotSeconds: BREAKER_SLOT, salt: 24, places: places.map((p) => p[0]), mirror: ["breakerRight", "breakerFarRight"],
    },
  };
}

// --- The wind on the water -------------------------------------------------------------------------------------------

// A whitecap's cells at its drawing f of six twelfths (storm.ts:319-326), from its left cell, row 0 its crest: it pops
// up as a cell, a crest three wide, four and five with a top, breaks in two, is a piece, and is gone. From 17 m/s
// spray blows east off its top, three drops a row over it running east with the drawings.
function capCells(cells, f, ox, oy, spray) {
  const width = [1, 3, 4, 5][Math.min(f, 3)];
  const shift = Math.floor((5 - width) / 2);
  for (let x = 0; x < width; x++) {
    if ((f === 4 && x === 2) || (f === 5 && x < 3)) continue;
    cells.set(ox + shift + x + "," + oy, 5);
  }
  if (f === 2 || f === 3) cells.set(ox + shift + 1 + "," + (oy - 1), 5);
  if (spray && f >= 2 && f <= 4) {
    for (let dx = 6 + f; dx < 11 + f; dx += 2) cells.set(ox + dx + "," + (oy - 2), 5);
  }
}

// A streak's cells e seconds after its cap (storm.ts:328-331): a row of ten cells at the crest's row drifting east at
// 0.15 × the wind cells a second, its cells wearing through as it ages, gone by 2 s.
function streakCells(cells, e, wind, ox, oy, seed) {
  const drift = Math.floor(e * 0.15 * wind);
  const long = Math.floor(10 * stormStep(11, 15, wind));
  for (let x = 0; x < long; x++) {
    if (cozy.rand(seed * 977 + x * 31) > e / 2) cells.set(ox + drift + x + "," + oy, 7);
  }
}

// The whitecaps' frames, at 8 a second (the brief's): a cap's six twelfths as five drawings (solar-clawd's first,
// second, fourth, fifth and sixth), then its streak or none, and an empty last frame, since variants hold their last
// frame to the end of the slot. Three drawings: a cap alone (0.75 s); a cap and its streak as the wind blows 15 m/s
// (2.63 s); a cap with spray and its streak at 19 m/s (2.38 s). Each lies at its own spot in its box, so caps of one
// row do not stand on one line.
const CAP_FPS = 8;
const CAP_DRAWINGS = [0, 1, 3, 4, 5];
const CAP_BOX = {w: 22, h: 6};
function stormWhitecaps(t) {
  const h = WIND_CELL;
  const books = [
    {name: "cap", frames: 6, at: [0, 3], wind: 0, spray: false},
    {name: "capStreak", frames: 21, at: [4, 5], wind: 15, spray: false},
    {name: "capSprayStreak", frames: 19, at: [1, 4], wind: 19, spray: true},
  ];
  for (const [k, book] of books.entries()) {
    t.flipbook(book.name, "storm", CAP_BOX.w * h, CAP_BOX.h * h, book.frames, (i, f) => {
      const cells = new Map();
      if (i === book.frames - 1) return;
      if (i < CAP_DRAWINGS.length) capCells(cells, CAP_DRAWINGS[i], book.at[0], book.at[1], book.spray);
      else if (book.wind > 0) streakCells(cells, (i - CAP_DRAWINGS.length) / CAP_FPS, book.wind, book.at[0], book.at[1], 31 + k);
      layCells(f, cells, h, 0, 0);
    }, {fps: CAP_FPS});
  }
  return books.map((b) => b.name);
}

// The whitecaps on the sea in front of the lighthouse, as solar-clawd's lattice has them (storm.ts:308-318): a place
// every 12 by 4 of its cells (24 × 8 pt), each with a cap now and then in slots of its own, by a chance from a quarter
// at 9 m/s to nine in ten from 20, thinning out down the sea (smoothstep(0.08, 0.025) of the depth over the window's
// height; at full screen, 982 pt). Here a row of the lattice is a counted item whose copies each pick a cap or none a
// slot (Task 7's variants with a count); the counts' slots differ, 2.7 to 4 s as solar-clawd's 2.5 to 4, so they do
// not pop together; the count follows how far the storm is up, so they come in over its 3 s by their number. The row
// nearest the horizon leaves out the rocks' foot, which this layer would draw over. solar-clawd's caps reach down the
// whole sea, 0.08 of the window's height (78 pt at full screen, thinning to half by 50); the rows here stop at 35 pt
// (their caps at 45), inside the sea of a window 600 pt tall (48 pt), since a row cannot know the window's height and
// a deeper one would stand on the sky under a smaller window's sea [mitt].
function stormWhitecapRows(t, books) {
  const h = WIND_CELL;
  const P = (wind) => 0.25 + 0.65 * stormStep(9, 20, wind);
  // cap, cap and streak, cap with spray and streak; streaks from about 14 m/s, spray from 17 (storm.ts:326, 330).
  // solar-clawd gives every cap of a wind the same streak and spray; its caps differ by their spot in their lattice
  // place and their own slots. A row's copies share their slots and these three drawings, so the mix is kept mixed at
  // every wind, or a row in a gale would be one drawing repeated in step [mitt].
  const mixes = [[9, [1, 0, 0]], [13, [1, 0, 0]], [14, [0.35, 0.65, 0]], [17, [0.25, 0.75, 0]], [18, [0.15, 0.45, 0.4]], [20, [0.1, 0.35, 0.55]]];
  const stopsAt = (thin) => mixes.map(([wind, weights]) => {
    const p = P(wind) * thin;
    return {wind, weights, none: Math.round((1000 * (1 - p)) / p) / 1000};
  });
  const rocksFrom = -Math.ceil(2.3 * FYR.s) - 2, rocksTo = Math.ceil(2.2 * FYR.s) + 2;
  const spanLeft = -3.75 * FYR.s;
  const rows = [];
  // The depth of each row's box top under the horizon; its caps' cells are 2 to 10 pt under that.
  const depths = [3, 11, 19, 27, 35];
  const rockFoot = 0.35 * FYR.s;
  // The second row's caps (their cells 13 to 21 under the horizon) would be drawn across the jetty to the islet, which
  // is a plate of `land` under these sprites, 44 to 64 right of the tower's middle. A cap's box is 44 wide, so that
  // row ends with its last box at the tower's middle and its caps stop left of the jetty; the water between the
  // jetty and the islet's right end has no caps of that row.
  const JETTY_ROW = 11, JETTY_LEFT_OF = 0;
  depths.forEach((depth, r) => {
    const thin = stormStep(0.08, 0.025, (depth + 4) / 982);
    const stagger = [0, 7, 15, 4, 11][r];
    const parts = depth + h < rockFoot
      ? [[spanLeft, rocksFrom - CAP_BOX.w * h], [rocksTo, FYR.R - 10]]
      : [[spanLeft + stagger, depth === JETTY_ROW ? JETTY_LEFT_OF : FYR.R - 18]];
    parts.forEach(([from, to], k) => {
      const id = "caps" + r + (parts.length > 1 ? "lr"[k] : "");
      t.place(id + "From", stormBox(from, -depth));
      t.place(id + "To", stormBox(to, -depth));
      // A whole row is three counts along the same line, their copies 24, 33 and 17 pt apart, each count with its own
      // slots and a third of the row's caps between them (its chance scaled by its spacing): the copies of one count
      // pop and streak in step, and one count alone would draw a dashed line of streaks in a gale; three counts that
      // interleave break it up [mitt]. A short row is one count at 24 pt.
      const spacings = to - from > 72 ? [24, 33, 17] : [24];
      spacings.forEach((spacing, n) => {
        const copies = Math.max(1, Math.round((to - from) / spacing) + 1);
        const share = spacings.length > 1 ? spacing / (24 * spacings.length) : 1;
        rows.push({
          id: id + (spacings.length > 1 ? "abc"[n] : ""), when: ["windAtLeast:9"],
          count: {signal: "stormAmount", from: id + "From", to: id + "To", max: copies},
          variants: {sprites: books, stops: stopsAt(thin * share), slotSeconds: 2.7 + 0.1 * rows.length, salt: 40 + rows.length},
        });
      });
    });
  });
  return rows;
}

// --- The wind in the air ---------------------------------------------------------------------------------------------

// A wind curl's cells at its step (storm.ts:356-368), relative to where it starts: a line twenty cells long ending in a
// swirl of a little more than a turn up and back against the wind, drawn on from its tail over eight steps, held, and
// wiped from its tail, drifting east a cell every other step, two drops flying on ahead. `up` turns it over.
function curlCells(cells, steps, up) {
  const whole = 20 + 3.2 * 3.4 * Math.PI;
  const drift = Math.floor(0.5 * steps);
  for (let y = -8; y <= 8; y++) {
    for (let x = 0; x < 60; x++) {
      const q = [x - drift, up ? -y : y];
      const v = [q[0] + 0.5 - 20.5, q[1] + 0.5 + 3.5];
      let along = q[1] === 0 && q[0] >= 0 && q[0] <= 20 ? q[0] : -1;
      for (let turn = 0; turn < 2; turn++) {
        let a = Math.atan2(v[0], v[1]);
        a = ((a % (2 * Math.PI)) + 2 * Math.PI) % (2 * Math.PI) + 2 * Math.PI * turn;
        if (a < 3.4 * Math.PI && Math.abs(Math.hypot(v[0], v[1]) - 4 * (1 - (0.12 * a) / Math.PI)) < 0.55) along = 20 + 3.2 * a;
      }
      let on = along >= (Math.max(0, steps - 14) * whole) / 8 && along < (steps * whole) / 8;
      if (steps > 3) {
        const d1 = [Math.floor(12 + 1.4 * steps), 2], d2 = [Math.floor(19 + 1.4 * steps), 5];
        if ((q[0] === d1[0] && q[1] === d1[1]) || (q[0] === d2[0] && q[1] === d2[1])) on = true;
      }
      if (on) cells.set(x + "," + y, 5);
    }
  }
}

// The curls' box, in half cells: 60 across from where it starts, 8 over and under its line.
const CURL_BOX = {w: 60, up: 8, down: 8};

// Two curls, one turned over: solar-clawd's 22 steps at its twelve a second (1.83 s), the turned one with an empty
// step after (1.92 s), since variants hold their last frame and no two loops of a layer may be alike (M5) [mitt: the
// brief's 22 frames at 8 a second, 2.75 s, are half again as slow as "white lines that move fast"]. The gust's curl is
// the first of them, shown through the whole of a gust's ride: both hold their last, empty frame instead of looping.
function stormCurls(t) {
  const h = WIND_CELL;
  const books = [{name: "curl", frames: 22, up: false}, {name: "curlUp", frames: 23, up: true}];
  for (const book of books) {
    t.flipbook(book.name, "storm", CURL_BOX.w * h, (CURL_BOX.up + CURL_BOX.down + 1) * h, book.frames, (i, f) => {
      if (i >= 21 && book.frames === 22) return;
      if (i >= 22) return;
      const cells = new Map();
      curlCells(cells, i, book.up);
      layCells(f, cells, h, 0, CURL_BOX.up * h);
    }, {fps: HOLD_HZ, hold: true});
  }
  // Where a curl may start (storm.ts:355): in front of the lighthouse, 2.8 s left of the tower's middle to 0.5 s
  // right, 0.3 to 1.4 s over the deck, low enough that its swirl stays inside the lighthouse's box; eight spots of
  // solar-clawd's random ones, a place each for a curl's box top left.
  const places = [];
  for (let k = 0; k < 8; k++) {
    const dx = (cozy.rand(k * 13 + 1) * 3.3 - 2.8) * FYR.s;
    const up = FYR.D + (0.3 + cozy.rand(k * 13 + 2) * 1.1) * FYR.s;
    const name = "curl" + k;
    t.place(name, stormBox(dx, up + CURL_BOX.up * h));
    places.push(name);
  }
  // Two streams of slots of 6 s, each with a curl now and then, from one in eight at 9 m/s to two in five from 20
  // (storm.ts:357); solar-clawd's streams start 3 s apart, and here the second's slots are 7 s, so they drift apart.
  const stops = [9, 14.5, 20].map((wind) => {
    const p = 0.12 + 0.28 * stormStep(9, 20, wind);
    return {wind, weights: [p / 2, p / 2], none: 1 - p};
  });
  const stream = (id, slot, salt) => ({
    id, when: ["windAtLeast:9"],
    variants: {sprites: books.map((b) => b.name), stops, slotSeconds: slot, salt, places},
  });
  return [stream("curls", 6, 61), stream("curlsToo", 7, 62)];
}

// --- The shark ------------------------------------------------------------------------------------------------------

// A shark's fin circling the tower in the water (storm.ts:120-144): grey-blue, its key off register, a line of foam
// where it cuts the water; swept back from the way it swims, left on the near side. solar-clawd's fin circles two laps
// in 20 s, 52 pt a second at the sides, which the format's tracks may not (a flipbook a scene pixel a tick at most, M8);
// here it swims one arc of a lap at that pace: it rises from behind the rocks on the far right, comes round the near
// side, and swims on behind the rocks on the far left, 16 s in all, 22 pt a second at its fastest [mitt]. On the far
// side the rocks hide it, which a fin in this layer, over the rocks, cannot do: it is shown only where it is clear of
// them. Its frames go by the event's age, one a second: rising over the first two, then whole, turned as it swims.
const FIN = {box: {w: 22, h: 19}, at: [11, 16], seconds: 16, keys: 9};
function stormShark(t) {
  const {s} = FYR;
  const start = -0.56, end = Math.PI + 0.56;
  const angle = (time) => start + ((end - start) * time) / FIN.seconds;
  const spot = (time) => {
    const a = angle(time);
    return [2.6 * s * Math.cos(a), -(0.45 * s + 0.4 * s * Math.sin(a))];
  };
  t.flipbook("fin", "storm", FIN.box.w, FIN.box.h, FIN.seconds, (k, f) => {
    const time = k + 0.5;
    const rise = stormStep(0, 2, time);
    const h = 0.45 * s * rise;
    const dir = Math.sin(angle(time)) > 0 ? -1 : 1;
    const off = 1.5;
    const tip = (() => {
      let u = 0;
      while (u < 1 && -0.12 + 0.1 * u * u < 0.15 * (1 - u) * (1 - u) - 0.05 * u) u += 0.01;
      return u;
    })();
    const outline = [];
    for (let n = 0; n <= 10; n++) {
      const u = (tip * n) / 10;
      outline.push([(0.15 * (1 - u) * (1 - u) - 0.05 * u) * s, u]);
    }
    for (let n = 10; n >= 0; n--) {
      const u = (tip * n) / 10;
      outline.push([(-0.12 + 0.1 * u * u) * s, u]);
    }
    const at = (vx, u, shift) => [FIN.at[0] + dir * vx + shift, FIN.at[1] - u * h + shift];
    if (h > 1) {
      f.poly(outline.map(([vx, u]) => at(vx, u, off)), 8);
      f.poly(outline.map(([vx, u]) => at(vx, u, 0)), 9);
    }
    const reach = 0.25 * s * rise;
    if (reach > 0.5) f.line(FIN.at[0] - reach, FIN.at[1], FIN.at[0] + reach, FIN.at[1], 1, 10);
  }, {fps: 1});
  const keys = [];
  for (let k = 0; k < FIN.keys; k++) {
    const time = (FIN.seconds * k) / (FIN.keys - 1);
    const [dx, y] = spot(time);
    const name = "fin" + k;
    t.place(name, stormBox(dx - FIN.at[0], y + FIN.at[1]));
    keys.push({t: time, place: name});
  }
  t.track("shark", 2 * FIN.seconds, keys);
  // One slot of 120 s in three has one, at a random moment, from 9 m/s (storm.ts:126-129): weather, not an event.
  t.schedule("shark", {salt: 19, slotSeconds: 120, chance: 1 / 3, seconds: FIN.seconds, when: {windAtLeast: 9}});
  return {id: "fin", sprite: "fin", track: "shark", schedule: "shark", when: ["storm"]};
}

// --- His watch and the gusts -----------------------------------------------------------------------------------------

// A gust (storm.ts:11-18): it blows him off his feet at his watch and out over the railing's right end, where he hangs
// from the end post and fights his way back on. Three ways, in turn: A hangs by both hands and pulls himself up; B
// hangs by one hand, pulls, slips back to one hand and pulls again; C hangs by both hands and comes over too fast,
// tumbling over the rail head first to sit on the deck and set his cap right. Each is a ride from his watch whose keys
// say where he is drawn and in which drawing, measured in ticks (a 24th of a second), since every key of a ride is on
// a tick. A gust is 9.5 s in all, whichever way: half a second braced, the ride, and braced at his watch to the end.
const GUST_SECONDS = 9.5;
const TICKS = 24;

// Where his feet's middle is, as scene pixels right of and up from where it stands at his watch, for his front hand in
// a frame of a pose, facing left, to close round the railing's end post: the post's last column, the row whose top is
// 5 over the deck. A point of his is the middle of its pixel (manAt), so the grip is that pixel's middle too, and he
// lands on whole pixels; there both hands of the hang close on either side of the rail's top bar, as on the board
// the owner chose them from.
function gripBy(parts, pose, frame) {
  const radius = parts.deckHalf - HALF_MAN;
  const watch = feetAt(placeAt(radius * Math.sin(1.25), parts.deck));
  const feet = feetFor([RAIL_HALF - 0.5, parts.deck + 4.5], pose, frame, "front", false);
  return [Math.round(feet[0] - watch[0]), Math.round(feet[1] - watch[1])];
}

// A gust's ride from its rows: each row a drawing (a pose, and a frame or the pose's clock), where it begins and, for a
// row that glides, where it ends, and how many ticks it lasts. A row that jumps begins with a jump key, a cut to its
// new drawing. A glide is a key at its start and one at its end, and when the next row jumps its end key sits a tick
// before the jump, so the row keeps its ticks; a row that glides into one that does not jump ends where that one
// begins. The ride's last key ends its last row.
function gustTrack(t, name, rows) {
  const keys = [];
  let tick = 0;
  const key = (at, row, by, jump) => {
    const k = {t: at / TICKS, place: "watch", pose: row.pose};
    if (row.frame !== undefined) k.frame = row.frame;
    if (by[0] !== 0 || by[1] !== 0) k.by = {dx: by[0], dy: by[1]};
    if (jump) k.jump = true;
    keys.push(k);
  };
  rows.forEach((row, n) => {
    key(tick, row, row.from, row.jump);
    const next = rows[n + 1];
    const end = tick + row.ticks;
    if (row.to && (!next || next.jump)) key(next ? end - 1 : end, row, row.to, false);
    else if (!next) key(end, row, row.from, false);
    tick = end;
  });
  t.track(name, 600, keys);
  return tick;
}

// The gusts by the wind's bands, one in a slot of their own length at a random moment in it [the brief's: solar-clawd's
// time between gusts shrinks smoothly from 40 s at 9 m/s to 15 s from 20], all weather; and the three scripts they
// start, which take turns by the event's slot.
function stormGusts(t, parts) {
  const h = WIND_CELL;
  const schedules = ["gust-9", "gust-14", "gust-20"];
  t.schedule("gust-9", {salt: 91, slotSeconds: 40, chance: 1, seconds: GUST_SECONDS, when: {windAtLeast: 9, windBelow: 14}});
  t.schedule("gust-14", {salt: 92, slotSeconds: 25, chance: 1, seconds: GUST_SECONDS, when: {windAtLeast: 14, windBelow: 20}});
  t.schedule("gust-20", {salt: 93, slotSeconds: 15, chance: 1, seconds: GUST_SECONDS, when: {windAtLeast: 20}});
  const grip = (pose, frame) => gripBy(parts, pose, frame);
  // Out: his heels slide, his feet leave the deck, the wind takes him and throws him out over the rail, at the post.
  const out = [
    {pose: "slip", frame: 0, from: [0, 0], to: [3, 0], ticks: 8},
    {pose: "slip", frame: 1, from: [3, 0], to: [7, 3], ticks: 7},
    {pose: "tumble", frame: 0, from: [7, 3], to: [15, 6], ticks: 11},
    {pose: "tumble", frame: 1, from: [15, 6], to: [23, 0], ticks: 11},
  ];
  const hangs = (pose, ticks) => ({pose, from: grip(pose, 0), ticks, jump: true});
  // He sinks to straight arms and pulls himself up the post.
  const pull = [
    {pose: "climb", frame: 0, from: grip("climb", 0), ticks: 12, jump: true},
    {pose: "climb", frame: 1, from: grip("climb", 1), ticks: 12, jump: true},
  ];
  // He heaves himself over the rail and lands on the deck.
  const back = [
    {pose: "climb", frame: 2, from: [16, 7], to: [6, 5], ticks: 13, jump: true},
    {pose: "climb", frame: 3, from: [4, 2], to: [0, 0], ticks: 8, jump: true},
  ];
  // Too much speed: head first over the rail, he sits on the deck, and sets his cap right.
  const roll = [
    {pose: "roll", frame: 0, from: grip("roll", 0), ticks: 7, jump: true},
    {pose: "roll", frame: 1, from: [4, 2], to: [0, -1], ticks: 7, jump: true},
    {pose: "roll", frame: 2, from: [0, 0], ticks: 22, jump: true},
    {pose: "roll", frame: 3, from: [0, 0], ticks: 14},
  ];
  const gusts = {
    gustA: [...out, hangs("blown", 82), ...pull, ...back],
    gustB: [...out, hangs("flail", 58), ...pull, hangs("flail", 26), ...pull, ...back],
    gustC: [...out, hangs("blown", 72), ...pull, ...roll],
  };
  // The curl that passes him as the gust takes him (storm.ts:351-355): from 14 half cells left of his feet and 6 up,
  // played once from the ride's start and held on its empty last frame to the ride's end.
  const radius = parts.deckHalf - HALF_MAN;
  const feet = radius * Math.sin(1.25);
  const watch = {place: "watch", facingRight: false};
  for (const [name, rows] of Object.entries(gusts)) {
    const ticks = gustTrack(t, name, rows);
    t.script(name, [
      {seconds: 0.5, ...watch, pose: "brace"},
      {seconds: ticks / TICKS, ride: name, pose: "blown", facingRight: false, show: ["gustCurl"]},
      {seconds: GUST_SECONDS - 0.5 - ticks / TICKS, ...watch, pose: "brace", hide: ["gustCurl"]},
    ], {schedules});
  }
  return {
    id: "gustCurl", sprite: "curl", hidden: true, when: ["storm"],
    anchor: stormBox(feet - 14 * h, parts.deck + 6 * h + CURL_BOX.up * h),
  };
}

// The storm put together: its palette, flipbooks, places, schedules and scripts, and its items: those on the sea, under
// the breakers (the whitecaps, the fin), the breakers, and the wind in the air, over everything else in the layer.
function keeperStorm(t, parts) {
  stormPalette(t);
  const breaker = stormBreakers(t);
  const capBooks = stormWhitecaps(t);
  const caps = stormWhitecapRows(t, capBooks);
  const curls = stormCurls(t);
  const fin = stormShark(t);
  const gustCurl = stormGusts(t, parts);
  return {sea: [...caps, fin], breaker, air: [...curls, gustCurl]};
}
