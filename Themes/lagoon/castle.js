// The sandcastle he builds, a part for each tenth of the agent's context, the bucket he carries the sand in, where it
// rests, and the script `build` that has him carry a bucket of sand to the castle for each new tenth.

// The castle's box on the sand: from x0 to x1 (from the right edge, negative leftward), its foot on the row `foot`, its
// middle at `mid`; its top no higher than `top`, a row under his feet's row on WALK, so that he never walks behind it.
const CASTLE = {x0: -72, x1: -46, mid: -59, foot: -27, top: WALK - 1};
// The pixel of the bucket's plate his hand takes.
const BUCKET_GRIP = {x: 9, y: 4};
// The ten castles' items, castle1 to castle10, each the whole castle with that many parts.
const CASTLE_IDS = Array.from({length: 10}, (_, i) => "castle" + (i + 1));
// The tipping books, tipBucket1 to tipBucket10, one for each part.
const TIP_IDS = CASTLE_IDS.map((_, i) => "tipBucket" + (i + 1));
// Where he stands to tip each part's bucket: left of the castle facing right (`castleDown`), or right of it facing
// left (`castleRight`), the side nearer the part, so that the bucket goes down within his hand's reach.
const CASTLE_SIDES = {left: {place: "castleDown"}, right: {place: "castleRight"}};
const PART_SIDE = ["left", "left", "left", "left", "right", "left", "right", "left", "left", "right"];
// How far past the carried bucket's near edge he sets it down upside down, toward the castle.
const DOWN_REACH = 6;
// The pose he tips the bucket out in, bent to the castle with his front arm low and forward: the pose he lays the
// bundle on the basket in.
const BUILD_POSE = "light";

// The castle's parts in the spec's order, each drawn in the castle's own box (26 x 14, y down from its top row, x from
// its left column), as a real one is built on a beach: the sand heaped up first, the moat dug round it and its sand
// piled on the near bank, a wall patted up before the heap, four towers turned out of the bucket (two behind the wall
// on the heap's shoulders, then two at its ends), a gate cut through the wall, shells pressed into it, and a palm
// leaflet stuck in the heap's top for a flag. The light comes from the left: a lit left side and top, a shaded right
// side and foot. Each part is drawn with its own inks and in a few whole pixels, to be read alone at 2 px a point.
const CASTLE_W = CASTLE.x1 - CASTLE.x0, CASTLE_H = CASTLE.top - CASTLE.foot + 1;

function castleInks(t) {
  const v = V(-20);
  return inkSet(t, sky, "castle", [
    ["lit", sand([0.94, 0.80, 0.56], v)], ["body", sand([0.80, 0.64, 0.44], v)], ["shade", sand([0.62, 0.48, 0.38], v)],
    ["dark", sand([0.40, 0.30, 0.30], v)], ["cast", sand([0.74, 0.64, 0.56], v)],
    ["moat", water([0.30, 0.66, 0.70], V(-26), 0.9)], ["moatLit", water([0.78, 0.96, 0.90], V(-26), 1.12)],
    ["shell", sand([1.0, 0.94, 0.88], v)], ["pink", dusk([0.96, 0.56, 0.58], v)],
    ["leaf", sky.warm(dusk([0.30, 0.58, 0.24], v), 0.4)], ["leafLit", sky.warm(dusk([0.60, 0.78, 0.30], v), 0.4)],
    ["stick", pale([0.52, 0.38, 0.28], v, 0.02, 0.76)],
    // The bucket's inks as `things` has them (sky.js), for the tipping books and the bucket full, which draw it with
    // the castle's inks.
    ["wood", pale([0.70, 0.54, 0.38], V(-10), 0.02, 0.8)], ["woodLit", pale([0.92, 0.78, 0.56], V(-10), 0.02, 0.86)],
    ["woodShade", pale([0.42, 0.31, 0.27], V(-10), 0.02, 0.72)],
    ["rope", pale([0.90, 0.82, 0.62], V(6), 0.02, 0.9)], ["ropeShade", pale([0.60, 0.50, 0.38], V(6), 0.02, 0.8)],
    // The damp sand he fills the bucket with at the wash's edge: the spit's wet rim (sky.js, `sand`'s `wet`).
    ["damp", sand([0.68, 0.60, 0.50], V(-28))],
  ]);
}

// A tower turned out of the bucket: five wide, its crenels on its top row, a ridge two rows under them where the
// bucket's hoop pressed, lit on its left and shaded on its right; `foot` is its lowest row.
function tower(p, K, x, top, foot) {
  p.box(x, top + 1, 5, foot - top, K.body);
  p.box(x, top + 1, 1, foot - top, K.lit);
  p.box(x + 4, top + 1, 1, foot - top, K.shade);
  for (const dx of [0, 2, 4]) p.box(x + dx, top, 1, 1, dx === 4 ? K.shade : K.lit);
  p.box(x, top + 3, 5, 1, K.shade);
  p.box(x + 1, top + 1, 3, 1, K.lit);
}

const CASTLE_PARTS = [
  // 1: a heap of sand, a dome lit on its left.
  (p, K) => {
    p.poly([[20, 12], [22, 10], [22, 12]], K.cast);
    p.poly([[6, 12], [7, 8], [9, 5.5], [12, 4], [14, 4], [17, 5.5], [19, 8], [20, 12]], K.body);
    p.poly([[6, 12], [7, 8], [9, 5.5], [12, 4], [13, 4], [11, 6], [10, 12]], K.lit);
    p.poly([[16, 12], [16.5, 7], [15, 4.6], [17, 5.5], [19, 8], [20, 12]], K.shade);
    p.box(7, 11, 13, 1, K.shade);
  },
  // 2: a moat dug round it, water in it, and its sand piled on the near bank.
  (p, K) => {
    p.box(1, 10, 2, 1, K.moat);
    p.box(23, 10, 2, 1, K.moat);
    p.box(0, 11, 2, 1, K.moat);
    p.box(24, 11, 2, 1, K.moat);
    p.box(1, 12, 24, 1, K.moat);
    for (const x of [5, 15]) p.box(x, 12, 2, 1, K.moatLit);
    p.box(2, 13, 22, 1, K.lit);
    p.box(3, 11, 1, 1, K.shade);
    p.box(22, 11, 1, 1, K.shade);
  },
  // 3: a wall patted up before the heap, crenellated.
  (p, K) => {
    p.box(4, 8, 18, 4, K.body);
    p.box(4, 8, 18, 1, K.lit);
    p.box(4, 8, 1, 4, K.lit);
    p.box(21, 8, 1, 4, K.shade);
    p.box(4, 11, 18, 1, K.shade);
    for (const x of [4, 8, 12, 16, 20]) p.box(x, 7, 2, 1, x === 20 ? K.shade : K.lit);
  },
  // 4 to 7: four towers, the two behind the wall on the heap's shoulders, then the two at its ends.
  (p, K) => tower(p, K, 5, 2, 7),
  (p, K) => tower(p, K, 16, 2, 7),
  (p, K) => tower(p, K, 1, 5, 11),
  (p, K) => tower(p, K, 20, 5, 11),
  // 8: a gate cut through the wall's middle, arched.
  (p, K) => {
    p.box(12, 9, 2, 1, K.dark);
    p.box(11, 10, 4, 2, K.dark);
    p.box(11, 9, 1, 1, K.shade);
    p.box(14, 9, 1, 1, K.shade);
  },
  // 9: shells pressed into the wall, white and pink.
  (p, K) => {
    for (const [x, ink] of [[6, "shell"], [9, "pink"], [16, "pink"], [18, "shell"]]) {
      p.box(x, 9, 2, 1, K[ink]);
      p.box(x, 10, 1, 1, K.shade);
    }
  },
  // 10: a palm leaflet on a stick in the heap's top, flying to the right.
  (p, K) => {
    p.box(12, 0, 1, 4, K.stick);
    p.box(13, 0, 4, 1, K.leafLit);
    p.box(13, 1, 5, 1, K.leaf);
    p.box(15, 1, 1, 1, K.leafLit);
    p.box(13, 2, 2, 1, K.leaf);
  },
];

// The castle with its first n parts, drawn far to near: the moat, the heap, the towers behind the wall, the wall, the
// towers at its ends, the gate and the shells in it, the flag on top.
function drawCastleParts(p, K, n) {
  for (const i of [1, 0, 3, 4, 2, 5, 6, 7, 8, 9]) if (i < n) CASTLE_PARTS[i](p, K);
}

function drawCastle(ctx) {
  const {t} = ctx;
  const {Tg} = ctx.I;
  const K = castleInks(t);
  // The bucket, as a plate y down from its top: its bail, its staves and its hoops, in the inks of `I` (the things'
  // for the plates, the castle's own copies of them for the tipping books). The one he carries and the one at rest are
  // two plates of the one drawing, since a layer's item may not draw a carried thing's plate.
  const bail = (p, I) => {
    p.box(1, 0, 1, 4, I.ropeShade);
    p.box(8, 0, 1, 4, I.ropeShade);
    p.box(1, 0, 8, 1, I.rope);
  };
  const staves = (p, I) => {
    p.poly([[0, 3], [10, 3], [9, 11], [1, 11]], I.wood);
    p.poly([[0, 3], [3, 3], [3, 11], [1, 11]], I.woodLit);
    p.box(0, 3, 10, 1, I.woodShade);
    p.box(1, 6, 9, 1, I.woodShade);
    p.box(1, 9, 8, 1, I.woodShade);
  };
  const drawBucket = (p, I) => { bail(p, I); staves(p, I); };
  // The damp sand he fills it with at the wash's edge, inside the bail: level with the rim and a low mound over it
  // while he fills it, then heaped over the rim, lit on its left as the castle is. In the castle's inks (those of
  // `things` are full): its own copies of the bucket's, the spit's wet sand, and the castle's pale `cast` for the lit
  // side.
  const sandIn = (p, I, full) => {
    p.box(1, 3, 8, 1, I.damp);
    if (full) {
      p.box(2, 2, 6, 1, I.damp);
      p.box(3, 1, 4, 1, I.damp);
      p.box(3, 1, 2, 1, I.cast);
      p.box(2, 2, 1, 1, I.cast);
    } else {
      p.box(3, 2, 4, 1, I.damp);
    }
  };
  const drawFull = (p, I) => { drawBucket(p, I); sandIn(p, I, true); };
  drawBucket(t.plate("bucket", "things", 10, 11), Tg);
  // He carries the one bucket on every trip, but where he tips it is the side of the castle the part stands on, so
  // there is a carried thing for each count of parts laid out (`bucket<k>`, building part k + 1), each the bucket's
  // own plate, set down at that part's side; `bucket10`, after the tenth, is only taken back.
  for (let k = 0; k <= CASTLE_IDS.length; k++) {
    const side = CASTLE_SIDES[PART_SIDE[Math.min(k, CASTLE_IDS.length - 1)]];
    t.carried("bucket" + k, {plate: "bucket", held: "arms", grip: BUCKET_GRIP, when: ["laid:" + k], setDown: side.place});
  }
  // The bucket as he fills it and full, on the empty one's box and grip, so that it fills on the pixels he holds it
  // on. One of each serves every trip: where he takes it is chosen once a run, by the empty bucket he carries out in
  // the trip's first step that carries, so neither needs a `setDown` of its own.
  const filling = t.plate("bucketFilling", "castle", 10, 11);
  drawBucket(filling, K);
  sandIn(filling, K, false);
  drawFull(t.plate("bucketFull", "castle", 10, 11), K);
  t.carried("bucketFilling", {plate: "bucketFilling", held: "arms", grip: BUCKET_GRIP});
  t.carried("bucketFull", {plate: "bucketFull", held: "arms", grip: BUCKET_GRIP});
  // The carried bucket as the engine draws it in his arms: a pixel takes the ink of the last shape that covers its
  // middle (CarriedSprites.raster), so its slanted staves have no softened edge. The bucket at rest and the tipping
  // books are drawn from these pixels, so that it changes hands on the same pixels.
  // At rest on the sand left of the castle, where his hands hold it as he stands at `bucket` (routine.js,
  // BUCKET_REST): its foot a row over his feet's.
  paintPixels(t.plate("bucketRest", "things", 10, 11), pixelsOf((p) => drawBucket(p, Tg), 10, 11), {x: 0, y: 0}, 0);

  // The castle with n parts, for n tenths laid out (`laid:n`), on one box, so that no part stands before he has
  // tipped its bucket out.
  const items = [];
  for (let n = 1; n <= CASTLE_IDS.length; n++) {
    const id = CASTLE_IDS[n - 1];
    drawCastleParts(t.plate(id, "castle", CASTLE_W, CASTLE_H), K, n);
    items.push({id, plate: id, anchor: {x: -CASTLE.x0, y: CASTLE.top, fromRight: true}, when: ["laid:" + n]});
  }

  // The bucket as he tips it out, a book for each part (`tipBucket<n>`, drawn only at `laid:n`): the script shows them
  // all as he bends to the castle, since a step with a pose of its own draws nothing carried, and the engine lays the
  // part out as that step begins. On its first tick the book lies on the carried full bucket's pixels in his hands (the
  // hand-over, the one tick the new part is seen before the bucket is on it); from the next it stands upside down on
  // the new part's own spot, its rim on the part's lowest row, and the damp sand it was packed with lies tipped out
  // over every pixel of the part the bucket does not cover (a part wider than the bucket: the heap, the moat, the wall
  // and the shells); it is lifted a row and three, and then it is back upright and empty in his hands, its last
  // drawing, held, on the carried empty bucket's pixels, and the part stands where the sand was. The books' box: from
  // 3 left of the carried bucket's at `castleDown` (HELD) to the right of the one carried at `castleRight` (facing
  // left, his hand mirrored: 22 - 25, the bucket's grip mirrored with it), 11 rows over the carried bucket's top, and
  // down to the row under the castle's foot, so that the bucket's rim on the lowest part (the moat's bank) is drawn.
  const HELD = heldAt(PLACES.castleDown, BUCKET_GRIP);
  const TIPBOX = {x: HELD.x + 3, y: HELD.y + 11};
  const IN = {x: TIPBOX.x + CASTLE.x0, y: TIPBOX.y - CASTLE.top};      // the castle's top left in the book
  // Tall enough for the carried bucket's 11 rows under the 11 over it, and for a rim on the row under the castle's foot.
  TIPBOX.h = Math.max(11 + 11, IN.y + CASTLE_H + 1);
  const RIGHT_HELD = TIPBOX.x - PLACES.castleRight.x + (23 - 1 - HOLD_HAND.x) - (10 - 1 - BUCKET_GRIP.x);
  TIPBOX.w = RIGHT_HELD + 10;
  const upright = pixelsOf((p) => drawBucket(p, K), 10, 11), down = pixelsOf((p) => staves(p, K), 10, 11);
  const full = pixelsOf((p) => drawFull(p, K), 10, 11);
  const books = [];
  for (let n = 1; n <= CASTLE_IDS.length; n++) {
    // The part's pixels: where the castle with n parts differs from the one with n - 1, a pixel round them.
    const was = pixelsOf((p) => drawCastleParts(p, K, n - 1), CASTLE_W, CASTLE_H);
    const now = pixelsOf((p) => drawCastleParts(p, K, n), CASTLE_W, CASTLE_H);
    const part = [];
    for (let y = -1; y <= CASTLE_H; y++) {
      for (let x = -1; x <= CASTLE_W; x++) {
        let near = false;
        for (let dy = -1; dy <= 1 && !near; dy++) {
          for (let dx = -1; dx <= 1 && !near; dx++) {
            const r = now[y + dy], q = was[y + dy];
            near = !!r && r[x + dx] !== undefined && r[x + dx] !== q[x + dx];
          }
        }
        if (near) part.push([x, y]);
      }
    }
    const foot = Math.max(...part.map((p) => p[1]));
    const right = PART_SIDE[n - 1] === "right";
    // The sand tipped out over the part, lit on its top row; the bucket upside down, its rim on the part's foot row,
    // at a fixed column within his hand's reach on his side (DOWN_REACH), whatever the part, lifted by `lift`.
    const inPart = new Set(part.map(([x, y]) => x + "," + y));
    const blank = () => Array.from({length: TIPBOX.h}, () => new Array(TIPBOX.w).fill(0));
    const tipped = (lift) => {
      const grid = blank();
      for (const [x, y] of part) {
        const lit = !inPart.has(x + "," + (y - 1));
        if (grid[IN.y + y] && IN.x + x < TIPBOX.w) grid[IN.y + y][IN.x + x] = lit ? K.lit : K.body;
      }
      // Upside down at his hand's reach (DOWN_REACH), its rim on the part's foot row, turned with him.
      const ox = right ? RIGHT_HELD - DOWN_REACH : 3 + DOWN_REACH, oy = IN.y + foot - 7 - lift;
      for (let y = 0; y < 8; y++) {
        for (let x = 0; x < 10; x++) {
          const k = down[10 - y][right ? x : 9 - x];
          if (k && grid[oy + y] && ox + x >= 0 && ox + x < TIPBOX.w) grid[oy + y][ox + x] = k;
        }
      }
      return grid;
    };
    const inHands = (bucket) => {
      const grid = blank();
      for (let y = 0; y < 11; y++) {
        for (let x = 0; x < 10; x++) grid[11 + y][right ? RIGHT_HELD + x : 3 + x] = bucket[y][right ? 9 - x : x];
      }
      return grid;
    };
    // Ticks of each drawing at 24 a second: in his hands full a tick, down 8, lifted a row 2 and three 2, back in his
    // hands empty.
    const drawings = [[1, inHands(full)], [8, tipped(0)], [2, tipped(1)], [2, tipped(3)], [1, inHands(upright)]];
    const frames = [];
    for (const [k, grid] of drawings) for (let i = 0; i < k; i++) frames.push(grid);
    const id = "tipBucket" + n;
    t.flipbook(id, "castle", TIPBOX.w, TIPBOX.h, frames.length, (k, f) => paintPixels(f, frames[k], {x: 0, y: 0}, 0), {fps: 24, hold: true});
    books.push({id, sprite: id, anchor: {x: TIPBOX.x, y: TIPBOX.y, fromRight: true}, hidden: true, when: ["laid:" + n]});
  }
  buildScript(t);
  const wave = drawWave(t, ctx.I, K);
  grillScript(t);
  return {bucketRest: {id: "bucketRest", plate: "bucketRest", anchor: BUCKET_REST}, castle: items, tip: books, wave};
}

// ---- the wave that takes the castle when the conversation compacts ----
// A swash bigger than the wash's: a broad tongue of water that runs up the sand from the waterline, over the castle
// and a row past its top, slowing as it climbs, stands there a moment and drains back down, faster as it goes, the
// way the backwash runs. It is drawn in whole pixels, as the wash is and in its inks: a thin sheet of water behind a
// white rim, with a lace of foam a few rows behind the rim. In each column it covers the rows from the waterline up,
// as many as the wave's height there times how far it has come, so that from one drawing to the next its front moves
// a row at most in every column. The tongue's crest is over the castle's middle, lower toward its two ends, and
// reaches further toward the steps on the right than toward him on the left, where it stops short of his feet and
// the bucket at rest. Rows count down from the horizon, columns from the right edge (negative leftward).
// Behind the rim and the lace, thin rows of darker water follow the front, `WAVE_BACKWASH` rows behind its top, so
// that it reads as a sheet running over the sand and not a mound. Where it has drained, the sand it covered is left
// damp and darker, a book of its own behind it (`waveDamp`), shown under the crest: it is uncovered as the water
// draws back, its top edge scalloped as the swash leaves it (`WAVE_DAMP.lobe` rows at most, every `WAVE_DAMP.lobeLen`
// columns or so) and its top row a shade lighter than what lies under it, so that it is no hard hump. It stands
// `WAVE_DAMP.dark` ticks after the water is off it; then three fronts go down it from its top edge toward the water,
// one behind the other, each a row of every column at most every `WAVE_DAMP.dry` ticks: the damp sand going a shade
// lighter, then lighter again, then dry, until it is gone. No tick changes the whole of it. It stops
// `WAVE_DAMP.short` rows over the waterline, where the sand's own damp band and the wash are.
const WAVE = {left: -90, right: -17, mid: -59.5, crest: 12, reachL: 30, reachR: 42, shape: 2.4};
const WAVE_BACKWASH = [6, 10, 14];
const WAVE_DAMP = {dark: 12, dry: 2, short: 4, lobe: 2, lobeLen: 4.3};

// Whole-pixel polygons of columns `cols` ([column, top row, the row under the bottom]) in `ink`: adjacent columns
// alike are one step, and a polygon takes at most 16 steps (64 points); the next one goes on from the same edge.
// An empty column ends a run.
function pixelSpans(f, cols, ink) {
  // A column run's outline: along the tops left to right and the bottoms back, a corner only where a row changes.
  const outline = (run) => {
    const edge = (row) => {
      const pts = [];
      run.forEach((s, k) => {
        const y = s[row];
        if (k === 0 || y !== run[k - 1][row]) pts.push([s[0], y]);
        if (k === run.length - 1 || y !== run[k + 1][row]) pts.push([s[0] + 1, y]);
      });
      return pts;
    };
    return [...edge(1), ...edge(2).reverse()];
  };
  let run = [];
  const flush = () => {
    if (!run.length) return;
    const pts = outline(run);
    if (pts.length === 4) f.box(run[0][0], run[0][1], run.length, run[0][2] - run[0][1], ink);
    else f.poly(pts, ink);
    run = [];
  };
  for (const s of cols) {
    if (s[2] <= s[1]) { flush(); continue; }
    if (run.length && (run[run.length - 1][0] !== s[0] - 1 || outline([...run, s]).length > 64)) flush();
    run.push(s);
  }
  flush();
}
// Its drawings at 24 a second: nothing (the first tick is the scene's own), up in RISE, standing at the crest in
// STAND, back down in FALL, and nothing, held.
const WAVE_TIMES = {rise: 40, stand: 12, fall: 48};
// The grill's step that shows the wave lasts until the crest's middle, when the castle goes under it.
const WAVE_CREST_AT = (1 + WAVE_TIMES.rise + WAVE_TIMES.stand / 2) / 24;

function drawWave(t, I, K) {
  const {Fo, Sa} = I;
  const W = WAVE.right - WAVE.left;
  // The waterline's row in each column (the row the near shore's line crosses), and the crest's top row there.
  const shore = [], top = [];
  for (let i = 0; i < W; i++) {
    const c = WAVE.left + i + 0.5;
    shore.push(Math.floor(-spitNear(c)));
    const u = (c - WAVE.mid) / (c < WAVE.mid ? WAVE.reachL : WAVE.reachR);
    // Past its reach it covers nothing: its top a row under the waterline.
    top.push(Math.abs(u) >= 1 ? shore[i] + 1 : Math.round(shore[i] - (1 - Math.pow(Math.abs(u), WAVE.shape)) * (shore[i] - WAVE.crest)));
  }
  // At its crest it covers every pixel the full castle draws, and a pixel round them.
  const castle = pixelsOf((p) => drawCastleParts(p, K, CASTLE_IDS.length), CASTLE_W, CASTLE_H);
  for (let y = 0; y < CASTLE_H; y++) {
    for (let x = 0; x < CASTLE_W; x++) {
      if (!castle[y][x]) continue;
      for (const dx of [-1, 0, 1]) {
        const i = CASTLE.x0 + x + dx - WAVE.left, row = -CASTLE.top + y - 1;
        if (top[i] > row || shore[i] < row + 2) throw new Error("the wave's crest leaves the castle's pixel " + x + "," + y + " bare");
      }
    }
  }
  const T0 = Math.min(...top), H = Math.max(...shore) - T0 + 1;
  const height = top.map((r, i) => shore[i] - r + 1);
  // How far up it has come: 0 to 1, eased out as it climbs and in as it drains, in twice as many whole steps as its
  // highest column has rows, so that the way down plays the way up's drawings and from tick to tick no column moves
  // more than a row, and only some of them move at once.
  const levels = 2 * Math.max(...height);
  if (levels > WAVE_TIMES.rise) throw new Error("the wave climbs more than a row a tick: " + levels / 2 + " rows in " + WAVE_TIMES.rise);
  const ease = [0];
  for (let k = 1; k <= WAVE_TIMES.rise; k++) ease.push(1 - Math.pow(1 - k / WAVE_TIMES.rise, 2));
  for (let k = 0; k < WAVE_TIMES.stand; k++) ease.push(1);
  for (let k = 1; k <= WAVE_TIMES.fall; k++) ease.push(1 - Math.pow(k / WAVE_TIMES.fall, 2));
  ease.push(0);
  const steps = ease.map((p) => Math.round(p * levels) / levels);
  // A drawing: the sheet as one polygon of whole pixels down to the waterline, its top row the rim, two rows where
  // the wave runs highest (toward the crest), and lace a row of short dashes three rows behind the rim.
  const draw = (f, p) => {
    const rows = height.map((h) => Math.round(p * h));
    const spans = [];
    rows.forEach((n, i) => { if (n > 0) spans.push([i, shore[i] - n + 1 - T0, shore[i] + 1 - T0]); });
    if (!spans.length) return;
    // From the top row `a` to the row under the bottom `b` of each column.
    const fill = (a, b, ink, list) => pixelSpans(f, (list || spans).map((s) => [s[0], a(s), b(s)]), ink);
    fill((s) => s[1], (s) => s[2], Fo.sheet);
    for (const d of WAVE_BACKWASH) {
      fill((s) => s[1] + d, (s) => s[1] + d + 1, Fo.backwash, spans.filter((s) => s[1] + d + 2 < s[2]));
    }
    const rim = (s) => Math.min(s[2], s[1] + (height[s[0]] > 14 ? 2 : 1));
    fill((s) => s[1], rim, Fo.foam);
    // The lace: a dash of two pixels every twelve columns, three rows behind the rim.
    for (const s of spans) {
      const y = s[1] + 3;
      if (s[0] % 12 === 0 && y < s[2] - 1) f.box(s[0], y, 2, 1, Fo.foam);
    }
  };
  t.flipbook("wave", "foam", W, H, ease.length, (k, f) => draw(f, steps[k]), {fps: 24, hold: true});
  const anchor = {x: -WAVE.left, y: -T0, fromRight: true};

  // The damp sand: in each column from the crest's top row, a scallop lower, down to `short` rows over the
  // waterline. Its book begins under the crest's middle, when the grill shows it, so the water is off it `fall` ticks
  // after the crest's half.
  const bottom = shore.map((r) => r - WAVE_DAMP.short - T0);
  const damp = top.map((r, i) => {
    const lobe = Math.round(WAVE_DAMP.lobe / 2 * (1 + Math.sin(i / WAVE_DAMP.lobeLen + 1)));
    return Math.max(0, shore[i] - WAVE_DAMP.short - r - lobe);
  });
  const highest = Math.max(...damp), lag = Math.ceil(highest / 2);
  // A drawing: the three fronts' shares of each column from its top (dry, lighter again, a shade lighter; each no
  // further down than the one after it), and the sand under them in the next ink; the top row left is a shade lighter
  // than its band.
  const dampDraw = (f, dry, drying, s2) => {
    const bands = [[], [], []];
    for (let i = 0; i < W; i++) {
      const h = damp[i], y0 = bottom[i] - h;
      const g = [dry, drying, s2].map((share) => y0 + Math.round(share * h));
      if (g[0] < y0 + h) {
        if (g[1] === g[0] && g[2] > g[0]) g[1] = g[0] + 1;
        else if (g[2] === g[0]) g[2] = g[0] + 1;
      }
      bands[0].push([i, g[0], g[1]]);
      bands[1].push([i, g[1], g[2]]);
      bands[2].push([i, g[2], y0 + h]);
    }
    pixelSpans(f, bands[0], Sa.drying);
    pixelSpans(f, bands[1], Sa.s2);
    pixelSpans(f, bands[2], Sa.damp);
  };
  const drained = WAVE_TIMES.stand / 2 + WAVE_TIMES.fall;
  const share = (n) => Math.max(0, Math.min(1, n / highest));
  const dampFrames = [];
  for (let k = 0; k < drained + WAVE_DAMP.dark; k++) dampFrames.push([0, 0, 0]);
  for (let n = 1; n <= highest + 2 * lag; n++) {
    for (let k = 0; k < WAVE_DAMP.dry; k++) dampFrames.push([share(n - 2 * lag), share(n - lag), share(n)]);
  }
  dampFrames.push([1, 1, 1]);
  t.flipbook("waveDamp", "sand", W, H, dampFrames.length, (k, f) => dampDraw(f, ...dampFrames[k]), {fps: 24, hold: true});
  return [
    {id: "waveDamp", sprite: "waveDamp", anchor, hidden: true, playsOut: true},
    {id: "wave", sprite: "wave", anchor, hidden: true, playsOut: true},
  ];
}

// The grill (the engine starts it when the conversation compacts): he goes to his spot a step from the castle and
// looks at it; the wave comes up the sand; on its crest, with the whole castle under the water, the castle's plates
// are hidden, and as it draws back the sand is bare. He looks on, the step the engine holds while the compaction
// lasts. The wave's book is out before that step: a compaction that ends early still sees it come and go.
function grillScript(t) {
  const at = {place: "castleView", pose: "look", facingRight: true};
  const book = (1 + WAVE_TIMES.rise + WAVE_TIMES.stand + WAVE_TIMES.fall + 1) / 24;
  t.script("grill", [
    {seconds: 0.5, ...at},
    {seconds: WAVE_CREST_AT, ...at, show: ["wave"]},
    {seconds: Math.ceil((book - WAVE_CREST_AT) * 4) / 4, ...at, hide: CASTLE_IDS, show: ["waveDamp"]},
    {seconds: 2, ...at},
  ]);
}

// For each new tenth, once he is free (`waits`): he walks to the bucket where it rests and reaches for it, takes it up
// (it changes hands on its own pixels: `bucketRest` hidden as the carried one comes), carries it to the wash's edge
// and stands there with it while the wash runs up round his feet and it fills with damp sand, level with its rim and
// then heaped over it (he fills it in `hold`: a step in a pose of its own draws nothing carried, and a step that
// showed a book of the bucket dipped in the wash would lay the part out there), carries it full to the castle and
// tips it out there, which is when the new part stands, takes
// it back up from where the tipping book left it on the carried bucket's pixels, carries it back to where it rests
// and sets it down there as he took it, and steps back to look at the castle. The engine lays the part out as the
// first step that shows anything begins, so no step before the tipping one shows anything; the castles drawn by what
// is laid out need no showing, and the step's show is what lays the part out.
function buildScript(t) {
  const carry = Array.from({length: CASTLE_IDS.length + 1}, (_, k) => "bucket" + k);
  t.script("build", [
    {seconds: 0.5, place: "bucket", pose: BUILD_POSE, facingRight: true},
    {seconds: 0.4, place: "bucket", facingRight: true, carry, hide: ["bucketRest"]},
    {seconds: 0.3, place: "fill", facingRight: false, carry},
    {seconds: 0.6, place: "fill", facingRight: false, carry: ["bucketFilling"]},
    {seconds: 1.0, place: "fill", facingRight: false, carry: ["bucketFull"]},
    {seconds: 0.4, place: "carried", carry: ["bucketFull"]},
    {seconds: 1.0, place: "carried", pose: BUILD_POSE, show: [...CASTLE_IDS, ...TIP_IDS]},
    {seconds: 0.4, place: "carried", carry, hide: TIP_IDS},
    {seconds: 0.4, place: "bucket", facingRight: true, carry},
    {seconds: 0.5, place: "bucket", pose: BUILD_POSE, facingRight: true, show: ["bucketRest"]},
    {seconds: 2.5, place: "castleView", pose: "look", facingRight: true},
  ], {starts: "tenth", waits: true});
}

// A drawing's pixels as the engine takes a carried thing's (CarriedSprites.raster): each pixel the ink of the last of
// its shapes, boxes and polygons, that covers the pixel's middle, 0 where none does. Rows of W, H of them.
function pixelsOf(draw, W, H) {
  const shapes = [];
  draw({box: (x, y, w, h, ink) => shapes.push({box: [x, y, w, h], ink}), poly: (pts, ink) => shapes.push({poly: pts, ink})});
  const covers = (s, px, py) => s.box
    ? px > s.box[0] && px < s.box[0] + s.box[2] && py > s.box[1] && py < s.box[1] + s.box[3]
    : insidePoly(s.poly, px, py);
  const rows = [];
  for (let y = 0; y < H; y++) {
    const row = [];
    for (let x = 0; x < W; x++) {
      let ink = 0;
      for (let i = shapes.length - 1; i >= 0; i--) {
        if (covers(shapes[i], x + 0.5, y + 0.5)) { ink = shapes[i].ink; break; }
      }
      row.push(ink);
    }
    rows.push(row);
  }
  return rows;
}

// Pixels from pixelsOf painted on a plate or a frame `p` from (o.x, o.y), turned a quarter (q 1: their top to the
// right) or a half (q 2), as runs of one ink along rows or along columns, whichever are fewer shapes.
function paintPixels(p, rows, o, q) {
  const H = rows.length, W = rows[0].length;
  const out = new Map();
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) {
      if (!rows[y][x]) continue;
      const [tx, ty] = q === 1 ? [H - 1 - y, x] : q === 2 ? [W - 1 - x, H - 1 - y] : [x, y];
      out.set(tx + "," + ty, rows[y][x]);
    }
  }
  const ink = (x, y) => out.get(x + "," + y) || 0;
  const w = q === 1 ? H : W, h = q === 1 ? W : H;
  const runs = (along) => {
    const list = [];
    for (let a = 0; a < (along ? h : w); a++) {
      let start = 0, cur = 0;
      for (let b = 0; b <= (along ? w : h); b++) {
        const k = b < (along ? w : h) ? (along ? ink(b, a) : ink(a, b)) : 0;
        if (k !== cur) {
          if (cur) list.push(along ? [start, a, b - start, 1, cur] : [a, start, 1, b - start, cur]);
          start = b;
          cur = k;
        }
      }
    }
    return list;
  };
  const byRows = runs(true), byColumns = runs(false);
  for (const [x, y, rw, rh, k] of byRows.length <= byColumns.length ? byRows : byColumns) p.box(x + o.x, y + o.y, rw, rh, k);
}
