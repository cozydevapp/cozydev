// The things on his ground and balcony: the seat by the door, the tea table at the balcony's trunk end with its pot,
// the rail he leans on, the hatch in the balcony's floor over the cot, the cot, the seat under the balcony where he
// shelters, the woodpile outside the balcony's post, and the chopping block by the path with its axe and the heap of
// rounds beside it. The seats, the table and the woodpile are drawn over the home's plate (h.c), after everything the
// home draws there; the block, the heap and the axe, far nearer than the home's plate reaches, are plates of their own
// (blockPlates), the axe apart so that a script can hide it; the pot is a plate of its own over the table; the hatch
// is a flipbook in `props` that swings as he goes through it; the rail and the cot are books of one drawing in `front`,
// the sprites layer that stands in front of him. The rounds the context adds to the woodpile are plates of their own
// in `land`, the newest apart from the older ones (logPlates); with nothing laid only the stakes stand.
//
// x counts from the trunk's middle and y up from its foot (rows under the foot are nearer), as the home's do.

// The seat by the door: its ends and its height, a log on the right root where he reads in the evening.
const SEAT = {x0: 37, x1: 51, h: 3};
// The tea table at the balcony's trunk end, behind him: its left end, its width and its top over the floor
// (cozy.reach.teaTable), and the pot on its near (left) end, its spout's tip at the table's left column.
const TEA_TABLE = {left: -47, w: 11, top: cozy.reach.teaTable};
const POT_ROWS = [
  "..KKK..",
  "C.CCPKK",
  "KCCCPK.",
  ".KCCPKK",
  "..KKK..",
];
// The hatch in the balcony's floor, over the cot: its opening, 24 wide from the cot's place.
const HATCH = {x0: -79, w: 24};
// The seat under the balcony, where he sits in the rain: a short log 3 tall between the post and the root.
const SHELTER_SEAT = {x0: -91, x1: -77, h: 3};
// The woodpile outside the balcony's post: its two stakes, and nothing between them until the context's logs are laid
// there from the ground up (logPlates) [the owner: "0% kanske borde vara helt tom? Och 10% då börjar man se?"]. The
// stakes stand a pixel over the top of nine logs, the most a real agent shows, so the pile reads full at nine; the
// tenth lies in the third row with them.
const PILE = {x0: -118, x1: -99, stake: 13};
// The rounds' rows: a row's middle over the foot, its rounds' middles from the pile's left stake (every other row set
// over by half a round, so each round lies in the hollow between two below), and their radius.
const ROUND_R = 2, ROW_H = 3.8;
const roundRow = (row) => 2 + row * ROW_H;
const roundsIn = (row) => {
  const xs = [];
  for (let col = 0; col < 5; col++) {
    const x = PILE.x0 + 3.5 + col * 4.4 + (row % 2) * 2;
    if (x <= PILE.x1 - 1.5) xs.push(x);
  }
  return xs;
};
// The chopping block by the path [the owner, "Huggningen och kubbens plats"]: on the open ground just right of the path
// down from the door, its left edge 58 left of the trunk's middle and its foot 44 rows nearer than the home's foot, 6
// tall. He stands at its right to chop (routine.js, `pile`), and the pale caps at its left, toward the path, light it
// at night (forest.js, PALE; night.js, capsByTheBlock).
const BLOCK = {x0: -58, x1: -50, y: -44, h: 6};
// The heap of unsplit rounds he takes the next one from, on the block's side away from the path [the spec, "Huggningen"]:
// at his right as he stands at the block, its left edge 25 left of the trunk's middle and its front a row nearer than
// the block's foot. He stands between the two, so the heap is never under him and nothing of it is behind him.
const HEAP = {x0: -25, y: -45};

function thingsParts(t, ctx, h) {
  const {HOME} = ctx;
  const {Hm, N} = ctx.I;
  const BY = BALCONY.y;
  {
    const c = h.c;
    // The tea table, behind him on the balcony: a round top 3 rows deep with a lit upper row, on a pole with a foot.
    const T = TEA_TABLE, mid = T.left + Math.floor(T.w / 2);
    c.box(T.left + 1, BY + T.top - 1, T.left + T.w - 1, BY + T.top, Hm.woodLit);
    c.box(T.left, BY + T.top - 2, T.left + T.w, BY + T.top - 1, Hm.wood);
    c.box(T.left + 1, BY + T.top - 3, T.left + T.w - 1, BY + T.top - 2, Hm.woodShade);
    c.box(mid, BY + 2, mid + 1, BY + T.top - 3, Hm.woodShade);
    c.box(mid - 2, BY + 1, mid + 3, BY + 2, Hm.woodShade);
    c.box(mid - 3, BY, mid - 2, BY + 1, Hm.woodShade);
    c.box(mid + 3, BY, mid + 4, BY + 1, Hm.woodShade);

    // A low seat by the door, on the right root, where he reads in the evening and stands when Claude asks.
    seatLog(c, SEAT, Hm);
    // The seat under the balcony, the same kind of log, where he sits out the rain.
    seatLog(c, SHELTER_SEAT, Hm);

    // The woodpile's two stakes outside the balcony's post; the rounds between them are the context's (logPlates).
    const P = PILE;
    c.box(P.x0, 0, P.x0 + 1, P.stake, Hm.frame);
    c.box(P.x1, 0, P.x1 + 1, P.stake, Hm.frame);
  }

  const logs = logPlates(t, ctx);
  const block = blockPlates(t, ctx);

  // The pot on the table's near end, hidden while it is in his hand (pour frames 1 and 2), so it is never in two
  // places: drawn by rows, a round body in the pale ink with its right column in shade, the spout at its left toward
  // him rising to its tip, the handle at its right, and an outline, lid and foot in the frame's dark.
  const PW = POT_ROWS[0].length, PH = POT_ROWS.length;
  const pot = stand(t, "teaPot", "home", PW, PH, 0, 0);
  {
    const ink = {K: Hm.frame, C: Hm.pale, P: Hm.paleShade};
    POT_ROWS.forEach((row, y) => {
      for (let x = 0; x < PW; x++) if (ink[row[x]]) pot.p.box(x, y, 1, 1, ink[row[x]]);
    });
  }

  // The hatch in the balcony's floor, a flipbook that the way at `cot` swings (routine.js, hatchWay). Shut (frame 0):
  // two leaves lying end to end on the floor as a strip two rows high, in the root door's ink, a seam where they meet
  // with a brass handle on it, and its hinges dark at the ends; under them the floor's edge is cut through at the
  // opening's two ends, so the floor is seen to open there. Open, each leaf turns up about its top outer corner, a bar
  // half the opening long and 2 thick drawn on whole pixels, to plumb in the last frame, its handle's half at its
  // free end, and the opening shows dark in the floor's edge between the hinges. The frame reaches 14 over the floor
  // for the plumb leaves; shut it draws the pixels the hatch's plate drew, on the same grid.
  const HATCH_FRAMES = 5, HT = 14, HH = HT + 3;
  t.flipbook("hatch", "home", HATCH.w, HH, HATCH_FRAMES, (k, f) => {
    const c = canvas(f, 0, HT, HATCH.w, HH), W = HATCH.w, m = W / 2;
    c.box(0, -3, 1, 0, Hm.frame);
    c.box(W - 1, -3, W, 0, Hm.frame);
    if (k === 0) {
      c.box(0, 0, W, 1, Hm.doorDark);
      c.box(0, 1, W, 2, Hm.door);
      c.box(0, 0, 1, 2, Hm.frame);
      c.box(W - 1, 0, W, 2, Hm.frame);
      c.box(m, 0, m + 1, 2, Hm.frame);
      c.box(m - 1, 2, m + 2, 3, Hm.brass);
      return;
    }
    c.box(1, -3, W - 1, 0, Hm.glass);
    const a = (Math.PI / 2) * k / (HATCH_FRAMES - 1), cos = Math.cos(a), sin = Math.sin(a);
    // A point of the left leaf, (u along it from its outer end, v up from its underside), turned about (0, 2); the
    // right leaf is its mirror about the hatch's middle.
    for (const side of [1, -1]) {
      const at = (u, v) => {
        const x = u * cos - (v - 2) * sin, y = 2 + u * sin + (v - 2) * cos;
        return side > 0 ? [x, y] : [W - x, y];
      };
      pixelQuad(c, [at(0, 0), at(m, 0), at(m, 2), at(0, 2)], Hm.door);
      pixelQuad(c, [at(m - 1, 0), at(m, 0), at(m, 2), at(m - 1, 2)], Hm.frame);
      const [hx, hy] = at(m - 0.5, 2.5);
      c.box(Math.floor(hx), Math.floor(hy), Math.floor(hx) + 1, Math.floor(hy) + 1, Hm.brass);
    }
  }, {fps: 24});

  // The cot under the balcony, hung from its floor: ropes, and the cloth with its lip drawn over him as he sleeps. A
  // book of one drawing, since `front`, the layer over him, is a sprites layer.
  const cot = standBook(t, "cot", "night", 70, 40, 5, 34, (c) => {
    const X0 = 0, X1 = 54, lip = [], sag = [];   // x from the balcony's outer post, y up from 46 over the foot
    for (let k = 0; k <= 12; k++) {
      const q = -1 + 2 * k / 12, drop = 1 - q * q, x = (X0 + X1) / 2 + q * (X1 - X0) / 2 * 0.86;
      const u = 26 - 20 * drop;
      sag.push([x, u]);
      lip.push([x, u + 2 + 3 * drop]);
    }
    c.poly([...lip, ...sag.slice().reverse()], N.cloth);
    c.poly([...lip.slice(2, 11), ...lip.slice(2, 11).reverse().map(([x, y]) => [x, y - 1.2])], N.clothLit);
    c.line(X0 + 2, 31, sag[0][0], sag[0][1] + 1, 1, N.pale);
    c.line(X1 - 2, 31, sag[12][0], sag[12][1] + 1, 1, N.pale);
  });

  // The rail along the balcony's floor, cozy.reach.teaRail tall, in front of him: posts every four, a top rail, and
  // the outer post standing two over it. A book of one drawing, as the cot is.
  const RAIL = cozy.reach.teaRail, RW = BALCONY.x1 - BALCONY.x0;
  const rail = standBook(t, "rail", "home", RW + 16, 16, 8, 12, (c) => {
    for (let x = 0; x < RW; x += 4) c.box(x, 0, x + 1, RAIL - 1, Hm.pale);
    c.box(0, RAIL - 1, RW, RAIL, Hm.pale);
    c.box(0, 0, 2, RAIL + 2, Hm.pale);
  });

  return {
    logs,
    block,
    pot: pot.item("teaPot", HOME.x + TEA_TABLE.left, HOME.foot + BY + TEA_TABLE.top + PH, {when: ["not-pouring"]}),
    hatch: {id: "hatch", sprite: "hatch", anchor: {x: Math.round(-(HOME.x + HATCH.x0)), y: HOME.foot + BY + HT, fromRight: true}, door: "cot"},
    rail: rail.item("rail", HOME.x + BALCONY.x0, HOME.foot + BY),
    cot: cot.item("cot", HOME.x - 96, HOME.foot + 46),
    // The middle of the pot's spout's tip, x from the trunk's middle and y up from its foot: the tea place's hand.
    spout: [TEA_TABLE.left + 0.5, BY + TEA_TABLE.top + PH - 1.5],
  };
}

// The woodpile grows with what is laid on it, two plates a count in `land`, both shown while exactly n of the tenths'
// logs are laid (`laid:<n>`, which the chop's trips set, wood.js): `logs<n>` draws the n - 1 older rounds from the
// ground up and `top<n>` the newest over them, so that the chop can hide the newest until he lays it there; at 0
// nothing is drawn and only the stakes stand. The pile follows what lies on it, not the context, so logs a compaction
// has emptied the context of stay until he takes them. The rounds fill the rows from the ground and from the left, a
// row before the next, as one stacks wood, each row with the shade behind its rounds as far as they reach. Ten rounds
// fill the three rows to one short.
//
// Together the two draw what one plate of n rounds drew: every shade box first, then every round. So the shade the
// newest adds to its row is drawn in `top<n>` before its round, except on a pixel row where an older round's edge
// reaches into it (the row under's tops): that row of it is in `logs<n>`, under the older round as before.
function logPlates(t, ctx) {
  const {HOME} = ctx;
  const {Hm} = ctx.I;
  const P = PILE, BY0 = 0;
  const slots = [];
  for (let row = 0; slots.length < 10; row++) for (const x of roundsIn(row)) if (slots.length < 10) slots.push([row, x]);
  // The shade behind a row's rounds, as far as its last one reaches: [x0, y0, x1, y1], y up from the foot.
  const shadeOf = (row, last) => {
    const y = roundRow(row);
    return [P.x0 + 1, Math.max(BY0, Math.round(y - ROW_H / 2)), Math.min(P.x1, Math.ceil(last + ROUND_R)), Math.round(y + ROW_H / 2)];
  };
  const shades = (rounds) => {
    const rows = new Map();
    for (const [row, x] of rounds) rows.set(row, Math.max(rows.get(row) || -Infinity, x));
    return new Map([...rows].map(([row, last]) => [row, shadeOf(row, last)]));
  };
  // The plate: from the left stake's right edge to the right stake, and from a row under the ground (the lowest
  // rounds' undersides reach into it) to the stakes' tops.
  const W = P.x1 - P.x0 - 1, H = P.stake - BY0 + 1;
  const items = [];
  for (let n = 1; n <= 10; n++) {
    const older = slots.slice(0, n - 1), [newRow, newX] = slots[n - 1];
    const before = shades(older), after = shades(slots.slice(0, n));
    // The newest's own shade: its row's box beyond the older rounds' box in that row.
    const [ax0, ay0, ax1, ay1] = after.get(newRow);
    const from = before.has(newRow) ? before.get(newRow)[2] : ax0;
    // The pixel rows of it that an older round's edge reaches into.
    const under = (y) => older.some(([row, x]) => {
      const cy = roundRow(row);
      return cy - ROUND_R < y + 1 && cy + ROUND_R > y && x - ROUND_R < ax1 && x + ROUND_R > from;
    });
    const name = "logs" + n, top = "top" + n;
    const s = stand(t, name, "home", W, H, -(P.x0 + 1), P.stake);
    for (const [, [x0, y0, x1, y1]] of before) s.c.box(x0, y0, x1, y1, Hm.woodShade);
    for (let y = ay0; y < ay1; y++) if (from < ax1 && under(y)) s.c.box(from, y, ax1, y + 1, Hm.woodShade);
    for (const [row, x] of older) logEnd(s.c, x, roundRow(row), Hm);
    const n1 = stand(t, top, "home", W, H, -(P.x0 + 1), P.stake);
    for (let y = ay0; y < ay1; y++) if (from < ax1 && !under(y)) n1.c.box(from, y, ax1, y + 1, Hm.woodShade);
    logEnd(n1.c, newX, roundRow(newRow), Hm);
    items.push(s.item(name, HOME.x, HOME.foot, {when: ["laid:" + n]}), n1.item(top, HOME.x, HOME.foot, {when: ["laid:" + n]}));
  }
  return items;
}

// The chopping block by the path, the heap of unsplit rounds beside it and the axe in it, three plates in `land` (x from
// the trunk's middle, y up from its foot). The block is a short round standing on end, its bark in shade with its lit
// side at the left, its cut top lit, and a dark key round it so it stands apart from the ground. The axe's head is sunk
// in the block's top and its haft rises toward where he stands, in the pale wood so that it stands apart from the
// ground; it is a plate of its own so that the chop can hide it while it is in his hands.
function blockPlates(t, ctx) {
  const {HOME} = ctx;
  const {Hm} = ctx.I;
  const B = BLOCK, top = B.y + B.h;

  const block = stand(t, "block", "home", 12, 10, -(B.x0 - 2), top + 2);
  {
    const c = block.c;
    c.box(B.x0 - 1, B.y, B.x1 + 1, top, Hm.frame);
    c.box(B.x0, B.y, B.x1, top - 1, Hm.woodShade);
    c.box(B.x0 + 1, B.y, B.x0 + 3, top - 1, Hm.wood);
    c.ellipse((B.x0 + B.x1) / 2, top, (B.x1 - B.x0) / 2 + 1, 1.5, Hm.woodLit);
  }

  // The heap: three rounds standing on end, as the block stands, the next ones to be set on it, each in the key, its
  // bark in shade with a lit side at the left, and its cut top lit with its heart a pixel of the middle wood.
  const H = HEAP;
  const heap = stand(t, "heap", "home", 16, 14, -(H.x0 - 1), H.y + 12);
  {
    const c = heap.c;
    const upright = (x0, foot, w, h) => {
      const mx = x0 + w / 2, top = foot + h;
      c.box(x0 - 1, foot - 1, x0 + w + 1, top, Hm.frame);
      c.ellipse(mx, top, w / 2 + 1, 2.4, Hm.frame);
      c.box(x0, foot, x0 + w, top, Hm.woodShade);
      c.box(x0, foot, x0 + 2, top, Hm.wood);
      c.ellipse(mx, top, w / 2, 1.5, Hm.woodLit);
      c.box(Math.floor(mx), top, Math.floor(mx) + 1, top + 1, Hm.wood);
    };
    upright(H.x0 + 5, H.y + 5, 6, 4);
    upright(H.x0 + 1, H.y + 1, 6, 5);
    upright(H.x0 + 9, H.y + 0, 5, 4);
  }

  const axe = stand(t, "axe", "home", 13, 11, -(B.x0 - 1), top + 10);
  {
    const c = axe.c;
    c.box(B.x0 + 1, top, B.x0 + 5, top + 3, Hm.stone);
    c.box(B.x0 + 1, top + 2, B.x0 + 5, top + 3, Hm.stoneLit);
    for (let k = 0; k < 6; k++) c.box(B.x0 + 4 + k, top + 3 + k, B.x0 + 6 + k, top + 4 + k, Hm.woodLit);
  }

  return [
    block.item("block", HOME.x, HOME.foot),
    heap.item("heap", HOME.x, HOME.foot),
    axe.item("axe", HOME.x, HOME.foot),
  ];
}

// A round's end toward us: the cut face lit, and its heart a pixel of the middle wood.
function logEnd(c, x, y, Hm) {
  c.ellipse(x, y, ROUND_R, ROUND_R, Hm.woodLit);
  c.box(Math.floor(x), Math.floor(y), Math.floor(x) + 1, Math.floor(y) + 1, Hm.wood);
}

// A short log lying across, `h` tall, its round end at the left lit and its top a lit row.
function seatLog(c, s, Hm) {
  c.box(s.x0, 0, s.x1, s.h, Hm.woodShade);
  c.box(s.x0, s.h - 1, s.x1, s.h, Hm.woodLit);
  c.ellipse(s.x0, s.h / 2, 1.6, s.h / 2, Hm.woodLit);
}

// A convex quad (canvas coordinates, y up) filled on whole pixels: every pixel whose middle lies inside it, a box a
// row's run, so a turning leaf's edges step and are never soft (Lighthouse's hatch). A quad too small to hold any pixel's
// middle still gets the pixel under its middle.
function pixelQuad(c, pts, ink) {
  const inside = (x, y) => {
    let sign = 0;
    for (let j = 0; j < pts.length; j++) {
      const [ax, ay] = pts[j], [bx, by] = pts[(j + 1) % pts.length];
      const cr = (bx - ax) * (y - ay) - (by - ay) * (x - ax);
      if (Math.abs(cr) < 1e-9) continue;
      if (sign === 0) sign = Math.sign(cr);
      else if (Math.sign(cr) !== sign) return false;
    }
    return true;
  };
  const xs = pts.map((q) => q[0]), ys = pts.map((q) => q[1]);
  const x0 = Math.floor(Math.min(...xs)), x1 = Math.ceil(Math.max(...xs));
  let drawn = false;
  for (let y = Math.floor(Math.min(...ys)); y < Math.ceil(Math.max(...ys)); y++) {
    let from = null;
    for (let x = x0; x <= x1; x++) {
      const hit = x < x1 && inside(x + 0.5, y + 0.5);
      if (hit && from === null) from = x;
      if (!hit && from !== null) {
        c.box(from, y, x, y + 1, ink);
        drawn = true;
        from = null;
      }
    }
  }
  if (!drawn) {
    const mx = xs.reduce((p, q) => p + q, 0) / xs.length, my = ys.reduce((p, q) => p + q, 0) / ys.length;
    c.box(Math.floor(mx), Math.floor(my), Math.floor(mx) + 1, Math.floor(my) + 1, ink);
  }
}

// A flipbook of one drawing, drawn as `stand` draws a plate: `draw` gets a canvas whose (0, 0) is `ox` from its left
// edge and `oy` rows under its top; item(id, x, y) stands that point at x from the window's right edge (negative
// leftward) and y over the horizon. It is for what stands in a sprites layer and never moves or plays.
function standBook(t, name, palette, W, H, ox, oy, draw) {
  t.flipbook(name, palette, W, H, 1, (k, f) => draw(canvas(f, ox, oy, W, H)), {fps: 1});
  return {
    item: (id, x, y) => ({id, sprite: name, anchor: {x: Math.round(-x + ox), y: Math.round(y + oy), fromRight: true}}),
  };
}
