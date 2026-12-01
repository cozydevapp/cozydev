// The wood he chops and carries. At every new tenth of the context he walks to the chopping block, sets a round on it,
// swings the axe through `cast` 0, 1 and 2 as on the page the owner chose from (.superpowers/sdd/2026-11-15-hugget/page/,
// sequence (a)), the round splits and the halves fall to the block's foot, he leaves the axe in the block, takes the
// halves up in his arms and lays them on the woodpile: the script `chop`, which the tenth starts. When the conversation
// compacts he takes the wood from the woodpile, carries it round the root's toe to the basket by the root door, bends
// and lays it in the basket, goes in at the root door and comes out again to look up at the pipe while the stove is
// lit: thicker smoke over the pipe, and the two small panes glowing warmer (night.js, `stoveGlow`). That is the script
// `grill`, which the engine starts at a compaction; in the theme's own words it is the carrying.
//
// The drawings are the second pass's sketch page's (.superpowers/sdd/2026-11-15-djupet-pass-2/sketch/, the chop from
// `djupet/wood.js`, the armful and the stove's smoke from `djupetB/wood.js`, and the basket and how he lays the wood in
// it from `djupet/wood.js`), as the owner chose them. What he holds lies in `front`, the layer over him: the axe in his
// hands as three books that stand at the block, and the armful as two books that follow him, one for each way he
// faces, since a follower is not mirrored. What lies at the block while he chops (the axe
// leaned against it, the round on it, the halves falling) is in `props`, behind him. The axe in the block is
// things.js's plate `axe`; the woodpile's newest round is its plate `top<n>` (logPlates), which the chop hides from its
// first step until he lays the halves on the pile.
//
// The places and the door edge the carrying goes by are routine.js's (`stack`, `toeFront`, `woodStep`), and the root
// door's swing for it is home.js's (`woodDoor`).
//
// Everything at the block is drawn in scene pixels of a window 960 × 600 (x from its left edge, rows down from its
// top; the horizon is row 420), as the sketch drew it, since he stands at `pile` there: his box's top left is (788,
// 478), facing left. An item stands by its anchor counted from the right edge and up from the horizon, so it keeps to
// him in every window. The axe's pixels are rounded half to even, as the page's were, so they are not the same drawing
// moved by whole pixels: a block or a home moved elsewhere needs the drawings made again, and the bake refuses it.

const SCENE_W = 960, HORIZON_ROW = 420;
// His box at `pile` (routine.js: at(BLOCK.x1, BLOCK.y), 172 from the right edge, feet on row 500).
const PILE_BOX = {x: 788, y: 478};
// The page the owner chose the chop from drew at the old block, his box at (740, 438): everything there is moved by this.
const HUGGET = {dx: 48, dy: 40};

// Python's round (half to even), so the axe's pixels are the page's to the pixel.
function pyRound(v) {
  const f = Math.floor(v), d = v - f;
  if (d > 0.5) return f + 1;
  if (d < 0.5) return f;
  return f % 2 === 0 ? f : f + 1;
}

// The axe in his hands, as sequence (a) drew it (comp.py, axe_px and from_hands): the haft from a point behind his back
// hand through his front hand, `length` along, on whole points in the lit wood; the head across its far end, 4 long and
// 2 thick, its edge lit; the head's pixels under the block's top row cut away in the hit. Points are in his box's
// pixels facing right (the sheet's), mirrored for facing left. Returns a map of "x,y" -> "haft" | "head" | "edge".
function axePixels(back, front, length, clipY) {
  const L0 = Math.hypot(front[0] - back[0], front[1] - back[1]);
  const ux = (front[0] - back[0]) / L0, uy = (front[1] - back[1]) / L0;
  const x0 = back[0] - ux, y0 = back[1] - uy, x1 = back[0] + length * ux, y1 = back[1] + length * uy;
  const L = Math.hypot(x1 - x0, y1 - y0), dx = (x1 - x0) / L, dy = (y1 - y0) / L;
  const out = new Map();
  const n = Math.floor(L * 4);
  for (let k = 0; k <= n; k++) out.set(pyRound(x0 + (x1 - x0) * k / n) + "," + pyRound(y0 + (y1 - y0) * k / n), "haft");
  const px = -dy, py = dx;
  for (let t = -1; t <= 2; t++) {
    for (const s of [0, 1]) {
      const x = x1 - dx * s + px * t, y = y1 - dy * s + py * t;
      if (clipY !== undefined && pyRound(y) > clipY) continue;
      out.set(pyRound(x) + "," + pyRound(y), t === 2 ? "edge" : "head");
    }
  }
  return out;
}
// Sequence (a)'s three holds: cast 0 held up before him, cast 1 swung back over his shoulder (the haft over his cap),
// cast 2 down in the block, the head sunk under its top.
const AXE = {
  up: [[19, 13], [21, 7], 9],
  back: [[19, 7], [14, 3], 11.5],
  hit: [[19, 17], [25, 16], 9, 15],
};

// The armful: three halves before his chest, two below and one on them, up to his chin, their ends toward us: a half
// round each, its split face lit with its heart and its bark under it, in a dark key, as the woodpile's ends are drawn.
// Drawn facing right; facing left is its mirror in his box.
const ARMFUL = [
  "...KKKKKKK...",
  "...KLLLLLK...",
  "...KLLMLLK...",
  "KKKKKLLLKKKKK",
  "KLLLLLKLLLLLK",
  "KLLMLLKLLMLLK",
  ".KLLLK.KLLLK.",
  "..KKK...KKK..",
];

// A flipbook from scene pixels: frames is a list of lists of [x, y, ink] in scene pixels (whole), drawn as 1 × 1 boxes
// joined into runs along a row; the book's box is all the frames' pixels with a pixel of room, and its item's anchor
// stands it there.
function pixelBook(t, name, palette, frames, opts) {
  let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
  for (const f of frames) for (const [x, y] of f) { x0 = Math.min(x0, x); y0 = Math.min(y0, y); x1 = Math.max(x1, x); y1 = Math.max(y1, y); }
  x0 -= 1; y0 -= 1; x1 += 2; y1 += 2;
  t.flipbook(name, palette, x1 - x0, y1 - y0, frames.length, (k, f) => {
    runsOf(frames[k], (x, y, w, ink) => f.box(x - x0, y - y0, w, 1, ink));
  }, opts || {fps: 1});
  return {item: (id, more) => Object.assign({id, sprite: name, anchor: {x: SCENE_W - x0, y: HORIZON_ROW - y0, fromRight: true}}, more || {})};
}

// Pixels as boxes, a run of one ink along a row each: put(x, y, w, ink).
function runsOf(px, put) {
  const rows = new Map();
  for (const [x, y, ink] of px) { if (!rows.has(y)) rows.set(y, new Map()); rows.get(y).set(x, ink); }
  for (const [y, row] of rows) {
    const xs = [...row.keys()].sort((a, b) => a - b);
    let start = xs[0], last = start;
    for (let i = 1; i <= xs.length; i++) {
      if (i < xs.length && xs[i] === last + 1 && row.get(xs[i]) === row.get(start)) { last = xs[i]; continue; }
      put(start, y, last - start + 1, row.get(start));
      if (i < xs.length) { start = xs[i]; last = start; }
    }
  }
}
// Pixels from rows of letters: rows[r][c] is the pixel (x + c, y + r); `inks` maps a letter to an ink, "." is none.
function fromRows(x, y, rows, inks) {
  const out = [];
  rows.forEach((row, r) => { for (let c = 0; c < row.length; c++) if (inks[row[c]]) out.push([x + c, y + r, inks[row[c]]]); });
  return out;
}
const mirrorRows = (rows) => rows.map((r) => r.split("").reverse().join(""));

function woodParts(t, ctx, things) {
  const {HOME} = ctx;
  const {Hm} = ctx.I;
  // The drawings at the block are in the window's pixels with him at `pile` (above): they hold only where the block
  // and the home stand now.
  const horizonRow = Math.round(600 * (1 - ctx.HORIZON));
  const pileBox = {x: SCENE_W + HOME.x + BLOCK.x1, y: horizonRow - (HOME.foot + BLOCK.y) - 22};
  if (horizonRow !== HORIZON_ROW || pileBox.x !== PILE_BOX.x || pileBox.y !== PILE_BOX.y) {
    throw new Error("wood.js: the block or the home has moved; the chop's drawings are made for his box at (788, 478)");
  }
  const land = [], props = [], front = [];

  // ---- the axe in his hands, three books of one drawing each, in `front` over him ----
  const axeInk = (kind) => kind === "haft" ? Hm.woodLit : kind === "edge" ? Hm.stoneLit : Hm.stone;
  const axeBook = (name, [back, frontHand, length, clipY]) => {
    const px = [];
    for (const [key, kind] of axePixels(back, frontHand, length, clipY)) {
      const [bx, by] = key.split(",").map(Number);
      px.push([PILE_BOX.x + 22 - bx, PILE_BOX.y + by, axeInk(kind)]);
    }
    return pixelBook(t, name, "home", [px]).item(name, {hidden: true});
  };
  front.push(axeBook("axeUp", AXE.up), axeBook("axeBack", AXE.back), axeBook("axeHit", AXE.hit));
  // The axe leaned against the block's near face while the round stands on it, its head up at his hand: he takes it
  // out of the block as he sets the round there, and up from here into his swing. Scene pixels, behind him in `props`.
  {
    const px = [];
    for (const [key, kind] of axePixels([782, 501], [784, 497.4], 9.6)) {
      const [x, y] = key.split(",").map(Number);
      px.push([x, y, axeInk(kind)]);
    }
    props.push(pixelBook(t, "axeLean", "home", [px]).item("axeLean", {hidden: true}));
  }

  // ---- the round on the block, and its halves ----
  // A round standing on end, 7 wide inside a dark key, its cut top a lit row and its lit side at the left; split, two
  // halves 4 wide a few pixels apart, the left one lit at its left and the right one in shade at its right (the page's
  // round_px, moved to the block by the path).
  const log = (out, x0, y0, x1, y1, litLeft) => {
    const box = (a, b, c, d, ink) => { for (let y = b; y < d; y++) for (let x = a; x < c; x++) out.set(x + "," + y, ink); };
    box(x0 - 1, y0 - 1, x1 + 1, y1, Hm.frame);
    box(x0, y0, x1, y1, Hm.wood);
    box(x0, y0, x1, y0 + 1, Hm.woodLit);
    if (litLeft) box(x0, y0, x0 + 1, y1, Hm.woodLit);
    else box(x1 - 1, y0 + 1, x1, y1, Hm.woodShade);
  };
  const toList = (m) => [...m].map(([k, ink]) => { const [x, y] = k.split(",").map(Number); return [x + HUGGET.dx, y + HUGGET.dy, ink]; });
  const whole = new Map();
  log(whole, 733, 448, 740, 454, true);
  // A half lying on the ground: its split face up, lit, and its bark under it, in a dark key.
  const lying = (out, x0, y0, w) => {
    for (let x = x0; x < x0 + w; x++) for (let y = y0; y < y0 + 3; y++) out.set(x + "," + y, Hm.frame);
    for (let x = x0 + 1; x < x0 + w - 1; x++) out.set(x + "," + (y0 + 3), Hm.frame);
    for (let x = x0 + 1; x < x0 + w - 1; x++) out.set(x + "," + (y0 + 1), Hm.woodLit);
    for (let x = x0 + 1; x < x0 + w - 1; x++) out.set(x + "," + (y0 + 2), x === x0 + 1 ? Hm.wood : Hm.woodShade);
  };
  // The split falling, as frames: on the block apart; tipping out, a pixel lower and two further apart; halfway down,
  // lying over; and on the ground, the left one before the block's left foot and the right one before its right,
  // nearer than the block, clear of the caps at its left and of his boots.
  const splitFrames = [];
  {
    const a = new Map(); log(a, 731, 449, 735, 454, true); log(a, 738, 449, 742, 454, false); splitFrames.push(toList(a));
    const b = new Map(); log(b, 729, 451, 733, 456, true); log(b, 740, 451, 744, 456, false); splitFrames.push(toList(b));
    const c = new Map(); lying(c, 727, 456, 7); lying(c, 739, 457, 7); splitFrames.push(toList(c));
    const d = new Map(); lying(d, 727, 460, 7); lying(d, 736, 461, 7); splitFrames.push(toList(d));
  }
  props.push(pixelBook(t, "roundOn", "home", [toList(whole)]).item("roundOn", {hidden: true}));
  // The split plays from the step that shows it, at 12 a second, and holds its last frame: the halves on the ground.
  const split = pixelBook(t, "split", "home", [splitFrames[0], splitFrames[0], splitFrames[1], splitFrames[2], splitFrames[3]], {fps: 12, hold: true});
  props.push(split.item("split", {hidden: true}));

  // ---- the armful, over him, following him ----
  // Wood only when wood lay on the pile (`not-laid:0`): a compaction with nothing there has him walk the carrying's
  // round with his hands empty.
  // Before his chest, his hands' row (walk: 16 and 17 of his box) at the halves' undersides: the armful's lowest row on
  // his box's row 18, and its front end two past his body's front. The anchor is from his left edge and over his feet.
  const armInks = {K: Hm.frame, L: Hm.woodLit, M: Hm.wood, S: Hm.woodShade};
  const armful = (name, rows, facingRight) => {
    const H = rows.length, Wd = rows[0].length;
    const top = 18 - H + 1, left = facingRight ? 21 - Wd + 1 : 22 - 21;
    const px = fromRows(0, 0, facingRight ? rows : mirrorRows(rows), armInks);
    t.flipbook(name, "home", Wd, H, 1, (k, f) => runsOf(px, (x, y, w, ink) => f.box(x, y, w, 1, ink)), {fps: 1});
    return {id: name, sprite: name, hidden: true, when: ["not-laid:0"], followsMan: true, anchor: {x: left, y: 22 - top}};
  };
  front.push(armful("armfulLeft", ARMFUL, false), armful("armfulRight", ARMFUL, true));

  // ---- the basket by the root door, left of its frame on the ground ----
  // A low basket of woven withies, 11 wide and 7 tall, two ears at its rim; full, three halves' ends stand over its
  // rim. The empty one always stands there; the full one, hidden until the carrying shows it, covers it, and only when
  // wood lay on the pile, as the armful.
  const BASKET = {x: -33, y: -1};   // its left edge from the trunk's middle, its foot's row over the home's foot
  const BW = {K: Hm.frame, O: Hm.wicker, P: Hm.wickerLit, Q: Hm.wickerShade, L: Hm.woodLit, M: Hm.wood, S: Hm.woodShade};
  const basketRows = [
    "K.........K",
    "KKKKKKKKKKK",
    "KPPPPPPPPPK",
    ".KOQOQOQOK.",
    ".KQOQOQOQK.",
    ".KOQOQOQOK.",
    "..KKKKKKK..",
  ];
  const fullRows = [
    "..KKK.KKK..",
    ".KLLLKLLLK.",
    "KKMLMKMLMKK",
    "KPPPPPPPPPK",
    ".KOQOQOQOK.",
    ".KQOQOQOQK.",
    ".KOQOQOQOK.",
    "..KKKKKKK..",
  ];
  // A plate from rows of letters, its foot on the basket's row; the item's anchor stands its top left there.
  const basketItem = (name, rws, more) => {
    const p = t.plate(name, "home", rws[0].length, rws.length);
    runsOf(fromRows(0, 0, rws, BW), (x, y, w, ink) => p.box(x, y, w, 1, ink));
    return Object.assign({id: name, plate: name, anchor: {x: -(HOME.x + BASKET.x), y: HOME.foot + BASKET.y + rws.length - 1, fromRight: true}}, more || {});
  };
  land.push(basketItem("basket", basketRows), basketItem("basketFull", fullRows, {hidden: true, when: ["not-laid:0"]}));

  // ---- the stove lit: thicker smoke over the pipe ----
  // Six puffs rising from the pipe's cap, each growing as it rises and leaning off to the right, in two opaque greys
  // whose undersides are in shade, their edges a halftone as they thin out. Over the engine's own smoke, in `props`;
  // the carrying's last step shows it, and it stops with the compaction.
  const PIPE = {x: 50, y: 120};   // the cap's middle from the trunk's middle and over the home's foot (routine.js, pipe)
  const SM = {puffs: 6, r0: 2.4, r1: 6.4, rise: 52, lean: 14, frames: 24};
  const SW = 44, SH = 64;
  t.flipbook("stoveSmoke", "home", SW, SH, SM.frames, (k, f) => {
    for (let q = 0; q < SM.puffs; q++) {
      const u = ((k / SM.frames) + q / SM.puffs) % 1;
      const r = SM.r0 + (SM.r1 - SM.r0) * u;
      const cx = 10 + SM.lean * u * u + 1.2 * Math.sin(u * 6 + q);
      const cy = SH - 4 - SM.rise * u;
      const sc = u > 0.6 ? cozy.screen(3, 45, 1 - (u - 0.6) * 1.8) : undefined;
      f.ellipse(Math.round(cx * 2) / 2, Math.round(cy * 2) / 2, r, r * 0.85, Hm.smokeShade, sc);
      f.ellipse(Math.round(cx * 2) / 2 - 0.5, Math.round(cy * 2) / 2 - 0.6, r * 0.78, r * 0.62, Hm.smoke, sc);
    }
  }, {fps: 8});
  props.push({id: "stoveSmoke", sprite: "stoveSmoke", hidden: true, when: ["compacting"],
    anchor: {x: -(HOME.x + PIPE.x - 10), y: HOME.foot + PIPE.y + SH - 6, fromRight: true}});

  // ---- the chop ----
  // A tenth's script that waits: each new tenth is a trip of its own, played in full and never started over, and the
  // engine counts the logs it has laid (`laid:<n>`, which the pile is drawn by) apart from the context's tenths. A
  // trip lays its log as its first step that shows anything begins, the round set on the block; that step hides the
  // newest log's plate `top<n>`, so the log is off the pile from the tick it is counted until the step at the pile
  // shows it again (a show after a hide lifts it), where only the one whose `laid` holds is drawn, and the log before
  // it stays on the pile while he walks to the block. The axe is in exactly one place throughout: in the block
  // (`axe`), leaned against it (`axeLean`) or in his hands (`axeUp`, `axeBack`, `axeHit`), each hidden on the step
  // that shows the next. Every step after the first names the place it is at, though he is already there: with the
  // window's motion still he does not walk, and a step at a place he is not at shows and hides nothing, so no axe
  // hangs at the block while he stands elsewhere and nothing is in his arms; the newest log is then on the pile from
  // the tick it is counted.
  const TOPS = Array.from({length: 10}, (_, i) => "top" + (i + 1));
  t.script("chop", [
    // 1. He goes on with what he was doing for a second.
    {seconds: 1},
    // 2. At the block he turns to the heap at his right and reaches for a round, then turns back with it, sets it on
    // the block and leans the axe against the block, and looks at it.
    {seconds: 1.2, place: "pile", pose: "light", facingRight: true},
    {seconds: 1.2, place: "pile", pose: "light", facingRight: false, hide: ["axe", ...TOPS], show: ["roundOn", "axeLean"]},
    {seconds: 1.2, place: "pile", pose: "stand", facingRight: false},
    // 3. The swing, each hold as on the page: up before him, back over his shoulder, and down; the round splits and
    // the halves fall.
    {seconds: 0.7, place: "pile", pose: "cast", frame: 0, facingRight: false, hide: ["axeLean"], show: ["axeUp"]},
    {seconds: 0.5, place: "pile", pose: "cast", frame: 1, facingRight: false, hide: ["axeUp"], show: ["axeBack"]},
    {seconds: 0.75, place: "pile", pose: "cast", frame: 2, facingRight: false, hide: ["axeBack", "roundOn"], show: ["axeHit", "split"]},
    // 4. The axe left in the block, his hands on it.
    {seconds: 0.6, place: "pile", pose: "cast", frame: 0, facingRight: false, hide: ["axeHit"], show: ["axe"]},
    // 5. He looks at the halves, bends to them and takes them up: they leave the ground into his arms on one tick.
    {seconds: 1.2, place: "pile", pose: "look", facingRight: false},
    {seconds: 0.8, place: "pile", pose: "light", facingRight: false},
    {seconds: 0.6, place: "pile", pose: "stand", facingRight: false, hide: ["split"], show: ["armfulLeft"]},
    // 6. He carries them to the woodpile, facing left all the way, and lays them on it: the newest log is there.
    {seconds: 1.2, place: "stack", pose: "light", facingRight: false, hide: ["armfulLeft"], show: TOPS},
    {seconds: 1.5, place: "stack", pose: "stand", facingRight: false},
  ], {starts: "tenth", waits: true});

  // ---- the carrying ----
  // He bends to the woodpile and takes the logs laid there in his arms (all ten `logs<n>` and `top<n>` hidden, whichever
  // holds), turns to carry them to the door's step, turns to the basket at its left and lays them
  // in it, goes in at the root door and out again (the door edge from `woodStep`), and looks up at the pipe from the
  // step while the stove is lit; the basket is empty again. The engine holds the last step while the conversation
  // compacts and 3 s after; the smoke and the glow have `compacting` too, so they go out with it while he stands on.
  // The engine keeps what is laid through the carrying, though the compaction empties the context, so a context that
  // falls while he walks to the pile or carries leaves the logs there and the wood in his arms; after it nothing is
  // laid. With nothing on the pile the armful and the full basket do not show (`not-laid:0`), and he walks the same
  // round with his hands empty, goes in and lights the stove. The armful he holds is the one for the way he faces, swapped on the
  // step that turns him. Every step that shows or hides something names its place, as the chop's do, so that with the
  // window's motion still none of them plays where he stands. When the script ends its hides are lifted: by then
  // nothing is laid, so no log comes back onto the pile.
  const LOGS = [...Array.from({length: 10}, (_, i) => "logs" + (i + 1)), ...TOPS];
  t.script("grill", [
    // 1. At the woodpile: he bends to it and takes the wood, then turns to carry it to the door.
    {seconds: 1.0, place: "stack", pose: "light", facingRight: false, hide: LOGS, show: ["armfulLeft"]},
    {seconds: 0.4, place: "stack", pose: "stand", facingRight: true, hide: ["armfulLeft"], show: ["armfulRight"]},
    // 2. On the door's step he turns to the basket at his left and lays the wood in it: the armful is gone on the tick
    // the basket is full.
    {seconds: 0.4, place: "woodStep", pose: "stand", facingRight: false, hide: ["armfulRight"], show: ["armfulLeft"]},
    {seconds: 1.2, place: "woodStep", pose: "light", facingRight: false, hide: ["armfulLeft"], show: ["basketFull"]},
    {seconds: 0.4, place: "woodStep", pose: "stand", facingRight: false},
    // 3. In at the root door and out again; on the step he looks up at the pipe while the stove is lit, and the basket
    // is empty.
    {seconds: 3, place: "door", pose: "look", facingRight: true, hide: ["basketFull"], show: ["stoveSmoke", "stoveGlow"]},
  ]);

  return {land, props, front};
}
