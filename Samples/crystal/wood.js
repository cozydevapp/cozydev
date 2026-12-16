// The wood: the air and its mist, the crowns high up, the far stems in the mist, the stems, the near stem he comes in
// behind, the floor, the mossy stone, the sunbeams by day, the lantern at rest (the core) and under the question (the
// flame); and the places the other sources stand on.
//
// Things come out of the dark through dots: the air is a weave of two inks far apart; the far stems and the crowns are
// stills in steps of 2 whose edges sink by the share of their block they cover; the stems are smooth near the core and
// sink into dots upward and inward, toward the text; the stone is smooth on top, where the core warms it, and sinks
// into moss and dark. No moonlight is drawn into a still: the moon's light is a lift of its own (sky.js), so a new moon
// leaves the core alone to light the wood.

// ---- the stone -----------------------------------------------------------------------------------------------------
// A rounded granite boulder low in the strip, its foot in the floor, its crown a little flattened, large enough that it
// and the druse on it stand as the strip's subject: with the lantern beside them they reach about 40 % up a window of
// 600. Its right flank comes down beside where he stands, its left stops short of the leftmost stem's foot.
const STONE = { x: 118, foot: 14, rx: 75, h: 78, lean: -0.12, seed: 4 };
// How far (x, u) lies inside the stone, the outline ragged; under 1 is inside. Under the foot it goes on a little
// into the floor, drawing in.
function stoneIn(x, u) {
  const b = STONE;
  const rag = 1 + 0.08 * fbm(x / 13 + b.seed, u / 11) + 0.03 * fbm(x / 3.5 + b.seed, u / 3);
  if (u >= b.foot) {
    const du = (u - b.foot) / b.h;
    const dx = (x - b.x - b.lean * b.rx * du) / b.rx;
    return (Math.pow(Math.abs(dx), 2.1) + Math.pow(du, 2.3)) * rag;
  }
  const dx = (x - b.x) / b.rx, du = (b.foot - u) / 10;
  return (Math.pow(Math.abs(dx) * (1 + 0.4 * du), 2.4) + du * du) * rag;
}
function stoneTopAt(x) {
  let u = STONE.foot;
  if (stoneIn(x, u) >= 1) return null;
  while (u < STONE.foot + STONE.h + 6 && stoneIn(x, u + 0.5) < 1) u += 0.5;
  return u;
}

// ---- the places ----------------------------------------------------------------------------------------------------
// The druse's size against the rule's own numbers (druse.js): its shafts, and so the box a grown form can reach, grow
// by this. The crystal's root stands on the stone's crown, as far left as keeps the grown form's widest reach clear of
// the lantern's stem (STEMS[2]), whose face toward the lantern takes its light.
const DRUSE_SIZE = 1.3;
const ROOT_X = 110;
// The lantern's hook on its branch, and how it hangs: how far it swings to each side, in what time (ticks), and how
// far below the hook its glass hangs. A lantern on a short bail swings as a pendulum of about a metre would, once in 2 s
// (2π√(l/g)), a few degrees in the wood's still air; 2 s is the question's loop, so its frames meet the calm's.
const LANTERN = { x: 190, u: 127, sway: 3 * Math.PI / 180, period: 48, reach: 12 };
// The fire, the flame in the lantern's glass, beside the crystal's top and over where he stands: the grown form, at every
// angle of its turn, stands clear of it.
const FIRE_X = LANTERN.x;
const PLACE = {
  root: { x: ROOT_X, u: stoneTopAt(ROOT_X) },
  fire: { x: LANTERN.x, u: LANTERN.u - 12 },
  stoneTop: (x) => stoneTopAt(x),
  stoneBox: { x0: STONE.x - STONE.rx - 2, x1: STONE.x + STONE.rx + 4, u0: STONE.foot - 10, u1: STONE.foot + STONE.h + 4 },
  // The gap in the crowns, facing the moon's highest stand: its box (`GAP` and `gapIn` give its ragged shape).
  // Everything bright in it lies in the strip's right 150 pt (C4), and a band of crowns 20 pt deep lies over it in a
  // window of 600.
  gap: { x0: 155, x1: 225, u0: 532, u1: 578 },
  // He comes in from the window's right edge behind the near stem (his feet).
  manEnters: { x: 262, u: 10 },
};
// Where he stands: his feet on the stone's foot line, where it sinks into the floor (`stoneIn` under its foot), in the
// lantern's pool on the floor (`POOL.top`); and his feet's middle as near the stone as lets the mug he holds out,
// `MUG.reach` before his box (23 pt wide, visit.js) in its rows, touch the stone's right flank and not cross it, so he
// stands at the stone, beside it and not before it.
const MUG = { reach: 2, rows: [12, 16] };               // his gaze frame's mug: before his box, and its rows from his hat
PLACE.manStands = (() => {
  const feet = STONE.foot - 5, top = feet + 22 - 1;
  let flank = STONE.x;
  for (let row = MUG.rows[0]; row <= MUG.rows[1]; row++) {
    for (let i = Math.floor(STONE.x); i < STONE.x + 2 * STONE.rx; i++) {
      if (stoneIn(i + 0.5, top - row + 0.5) < 1) flank = Math.max(flank, i + 1);
    }
  }
  return { x: flank + MUG.reach + 23 / 2, u: feet };
})();
// Where his light comes from, in the window (x right, y up, z toward the eye), from the middle of his box:
// `fire`, the side of him that takes the lantern's warm light, above him and a little to his left, and `key`, the light
// he is shaded by, the lantern's and the gap's above it together (visit.js).
PLACE.manLight = { fire: norm([-0.13, 0.95, 0.3]), key: norm([-0.2, 0.85, 0.48]) };
// Where a grown form can reach: up from the root, leaning outward to each side.
PLACE.crystalBox = { x0: ROOT_X - 46 * DRUSE_SIZE, x1: ROOT_X + 46 * DRUSE_SIZE, u0: PLACE.root.u - 2,
  u1: PLACE.root.u + 118 * DRUSE_SIZE };

// The gap: an opening in the crowns high over the lantern where they fail to close, an irregular hole carved out of
// their one mass, wider than tall, its lower left lobe where the moon rises into it and its lower right where it sets
// out of it. Its rim is the crowns' own needles: tufts of them reaching in toward its middle, each a sharp tooth of
// its own length, ragged again at two finer scales. How far (x, u) lies inside it, under 1 inside. Its top stays well
// under a window of 600's top edge and its foot over the crowns' underside, so the crowns close round it on all sides.
const GAP = { x: 190, u: 552, rx: 32, ru: 26 };
const GAP_LOBES = [[191, 555, 27, 19], [169, 548, 13, 12], [212, 545, 12, 10], [182, 568, 13, 9], [200, 566, 10, 8]];
// The crowns that push into it: a clump hanging into its top right and one rising into its lower left, so it is the
// space between crowns and not a hole cut in one.
const GAP_CROWNS = [[208, 577, 10, 9], [158, 536, 10, 8], [227, 556, 6, 7]];
// The needle tufts round its rim: this many round it, each reaching in up to this share of the way to its middle.
const GAP_TEETH = 12, GAP_TOOTH = 0.5;
function gapTooth(x, u) {
  const a = Math.atan2((u - GAP.u) / GAP.ru, (x - GAP.x) / GAP.rx), c = Math.cos(a), sn = Math.sin(a);
  const s = (a / TAU + 0.5) * GAP_TEETH + 0.7 * fbm(c * 1.8 + 5, sn * 1.8 + 5);
  const n = Math.floor(s), f = s - n;
  const size = GAP_TOOTH * (0.25 + 0.75 * h2(((n % GAP_TEETH) + GAP_TEETH) % GAP_TEETH * 1.73 + 0.5, 3.31));
  return size * Math.pow(1 - Math.abs(2 * f - 1), 1.3);
}
// The needles at the rim, finer than the crowns' cells of 2 pt: each a thin strand reaching in from the rim, tapering
// to its tip, its own length, with sky between strands. Whether one lies at (x, u), drawn with the stems in points.
const GAP_STRANDS = 96;
function gapNeedle(x, u) {
  if (u < 500) return false;
  const d = gapIn(x, u);
  if (d >= 1 || d < 0.7) return false;
  const a = Math.atan2((u - GAP.u) / GAP.ru, (x - GAP.x) / GAP.rx);
  const s = (a / TAU + 0.5) * GAP_STRANDS, m = Math.floor(s), f = s - m;
  if (h2(m * 0.913 + 2.1, 7.7) < 0.35) return false;
  const length = 0.06 + 0.2 * h2(m * 1.37, 4.4);
  return Math.abs(2 * f - 1) < 0.85 * (1 - (1 - d) / length);
}
function gapIn(x, u) {
  let d = 9;
  for (const [lx, lu, rx, ru] of GAP_LOBES) d = Math.min(d, Math.hypot((x - lx) / rx, (u - lu) / ru));
  for (const [cx, cu, rx, ru] of GAP_CROWNS) {
    const e = Math.hypot((x - cx) / rx, (u - cu) / ru);
    if (e < 1) d = Math.max(d, 1 + 0.5 * (1 - e));
  }
  const rag = 1 + 0.12 * fbm(x / 11 + 11, u / 9) + 0.07 * fbm(x / 2.6, u / 2.2 + 3);
  return d * rag / (1 - gapTooth(x, u));
}

// ---- the stems -----------------------------------------------------------------------------------------------------
// The stems between the far wood and the stone: middle x at the foot, width, foot, lean (pt across over the height),
// and for three of them the height where they run up into the crowns, which keeps half their dots up to it.
const STEMS = [
  { x: STONE.x - STONE.rx - 13, w: 14, foot: 36, lean: 3, seed: 1 },
  { x: 86, w: 20, foot: 26, lean: -4, seed: 2, crown: 520 },
  { x: 176, w: 10, foot: 52, lean: 2, seed: 3, crown: 520 },
  { x: 210, w: 16, foot: 38, lean: -2, seed: 5, crown: 520 },
];
// The near stem at the right edge, which he comes in behind.
const NEAR = { x: 252, w: 30, foot: -4, lean: -3, seed: 7 };

// A stem's middle and half width at u, and its shape at (x, u): s across it −1…1, or null outside it.
function stemAt(s, x, u) {
  if (u < s.foot - 3) return null;
  const rise = Math.max(0, u - s.foot);
  const mid = s.x + s.lean * rise / HEIGHT + 0.8 * fbm(u / 60, s.seed);
  // The foot flares into roots.
  const half = s.w / 2 * (1 + 0.7 * Math.exp(-rise / 7)) + 0.4 * fbm(u / 9, s.seed + 3);
  const across = (x - mid) / half;
  if (Math.abs(across) > 1) return null;
  return { across, half, rise };
}
// The bark's tone across a stem: a round trunk lit from the right, where the crowns open toward the gap, its lit side
// pale with a bright edge a point in, its shade side dark, with furrows and plates of bark.
const SIDE = norm([0.75, 0, 0.66]);
function barkTone(s, x, u, a) {
  const round = Math.sqrt(Math.max(0, 1 - a * a));
  const facing = Math.max(0, a * SIDE[0] + round * SIDE[2]);
  const furrow = vnoise(x / 1.6 + s.seed * 7, u / 16);
  const plate = vnoise(x / 3 + s.seed, u / 5);
  let tone = 0.04 + 0.56 * Math.pow(facing, 1.6) + 0.07 * (plate - 0.5);
  if (a > 0.55 && a < 0.82) tone += 0.08;                 // the lit edge
  if (furrow < 0.32) tone *= 0.5;
  return clamp(tone, 0.02, 0.64);
}
// A stem's coverage: whole near the core, sinking into dots upward and with its distance from the core, and toward the
// text; a stem that carries a clump of its own keeps half its dots up to it, so it is seen to run into it.
function stemCover(s, x, u) {
  const away = Math.abs(x - ROOT_X);
  const up = smooth(110, 520, u + 0.9 * away), inward = smooth(110, 0, x);
  const carried = s.crown ? 0.5 * smooth(s.crown + 12, s.crown - 4, u) : 0;
  const cover = clamp(Math.max(1 - 0.82 * up - 0.35 * inward, carried), 0.1, 1);
  // A stem goes up into the crowns round the gap and never across it, so no bark lies before the moon.
  return u > 470 ? cover * smooth(1, 1.5, gapIn(x, u)) : cover;
}

// ---- the floor -----------------------------------------------------------------------------------------------------
// Moss and needles, sinking into the mist as it goes back toward the far stems' feet.
const FLOOR_BACK = 96;
function floorCover(x, u) {
  const back = FLOOR_BACK + 10 * fbm(x / 30, 2.2);
  return clamp(1 - smooth(18, back, u + 6 * fbm(x / 11, u / 5)), 0, 1);
}
function floorTone(x, u) {
  const hummock = vnoise(x / 9, u / 3.5), needles = vnoise(x / 1.4, u / 1.1);
  return clamp(0.06 + 0.2 * hummock * (1 - smooth(0, 90, u) * 0.5) + 0.06 * (needles - 0.5), 0.02, 0.36);
}

// ---- the far stems -------------------------------------------------------------------------------------------------
const FAR = (() => {
  const r = mulberry(17), out = [];
  for (let x = 2; x < WIDTH + 4;) {
    out.push({ x, w: 2.5 + 3.5 * r(), foot: 74 + 26 * r(), lean: (r() - 0.5) * 6, pale: r() });
    x += 6 + 11 * r();
  }
  return out;
})();
function farStemAt(x, u) {
  for (const s of FAR) {
    if (u < s.foot) continue;
    const mid = s.x + s.lean * (u - s.foot) / HEIGHT;
    const half = s.w / 2 * (1 + 0.5 * Math.exp(-(u - s.foot) / 5));
    if (Math.abs(x - mid) <= half) return s;
  }
  return null;
}

// ---- the crowns ----------------------------------------------------------------------------------------------------
// The crowns close high up into one mass across the strip's top, the gap the one hole in it: its underside hangs in
// rounded tufts with the air between their feet, a ragged line at about 70 pt under a window of 600's top; inside it
// clumps of boughs lie over each other, each lit on its top, the far ones darker, and where none lies the mass is the
// shade between them.
const CANOPY_FOOT = 520, CANOPY_TUFT = 13;
const GAP_RIM = 1.16;                                  // how far out of the gap (`gapIn`) its checkered rim reaches
// The underside's height at x: each tuft's rounded foot hangs lowest at its middle, the cusps between tufts higher.
function canopyFoot(x) {
  const w = 9 + 3 * fbm(x / 40, 7.7);
  const hang = Math.pow(Math.abs(Math.sin(x / w + 2.2 * fbm(x / 33, 5.1))), 0.55);
  return CANOPY_FOOT + 6 * fbm(x / 45 + 3, 1.3) + CANOPY_TUFT * (1 - hang) - CANOPY_TUFT / 2 + 1.2 * (vnoise(x / 1.3, 2.1) - 0.5);
}
function makeClump(r, x, u, R, far, seed) {
  // Tufts laid over an ellipse wider than high, the lower ones wider, each a rounded lump lit on its top.
  const tufts = [], n = 4 + Math.floor(R / 4);
  for (let t = 0; t < n; t++) {
    const a = r() * TAU, d = Math.sqrt(r());
    const tu = u + Math.sin(a) * d * R * 0.42;
    const low = smooth(u + R * 0.4, u - R * 0.4, tu);
    tufts.push({ x: x + Math.cos(a) * d * R * (0.7 + 0.25 * low), u: tu, r: R * (0.26 + 0.22 * r()) * (0.85 + 0.3 * low) });
  }
  tufts.sort((p, q) => q.u - p.u);                      // the lower tufts lie over the higher
  const pad = R * 1.3;
  return { x, u, R, far, seed, tufts, x0: x - pad, x1: x + pad, u0: u - pad * 0.75, u1: u + pad * 0.75 };
}
const CROWNS = (() => {
  const r = mulberry(29), out = [];
  // The clumps in the mass: each one's height and size its own, the far ones higher and smaller on the whole.
  for (let n = 0; n < 46; n++) {
    const far = r();
    const x = -14 + r() * (WIDTH + 28), u = CANOPY_FOOT + 8 + 130 * r() + 10 * far;
    const R = (12 + 22 * Math.pow(r(), 1.3)) * (1 - 0.35 * far);
    out.push(makeClump(r, x, u, R, far, n * 3.7 + 1));
  }
  // The crowns that close round the gap, near, so its rim is their needles.
  const ring = mulberry(41);
  for (let n = 0; n < 13; n++) {
    const a = (n + 0.4 * ring()) / 13 * TAU, R = 15 + 9 * ring();
    const x = GAP.x + Math.cos(a) * (GAP.rx + R * 0.55), u = GAP.u + Math.sin(a) * (GAP.ru + R * 0.5);
    out.push(makeClump(ring, x, u, R, 0.1 * ring(), 120 + n * 2.3));
  }
  out.sort((a, b) => b.far - a.far || b.u - a.u);      // the far drawn first, the near and low over them
  return out;
})();
// The shade inside the mass where no clump lies in front: a clump of its own, far and dim, seen from under.
const CANOPY_SHADE = { u: CANOPY_FOOT + 70, R: 70, far: 0.5, seed: 77 };
function crownIn(c, x, u) {
  if (x < c.x0 || x > c.x1 || u < c.u0 || u > c.u1) return null;
  // The tuft that lies in front here, and how far inside it; the edge notched by needles.
  const rag = 1 + 0.16 * fbm(x / 2.2 + c.seed, u / 1.8) + 0.1 * fbm(x / 6, u / 5 + c.seed);
  let hit = null;
  for (const t of c.tufts) {
    const dx = (x - t.x) / t.r, du = (u - t.u) / t.r;
    const k = (dx * dx + du * du * (du < 0 ? 1.5 : 1)) * rag;
    if (k < 1) hit = { t, k, dx, du };
  }
  return hit;
}
// The clump in front at (x, u) and its tuft, or the mass's shade; null under the crowns' underside and in the gap.
function crownAt(x, u) {
  if (u < CANOPY_FOOT - CANOPY_TUFT || u < canopyFoot(x)) return null;
  if (u > 480 && gapIn(x, u) < 1) return null;           // the gap: open sky
  let hit = null;
  for (const c of CROWNS) {
    const at = crownIn(c, x, u);
    if (at) { at.c = c; hit = at; }
  }
  return hit || { c: CANOPY_SHADE, k: 0.5, dx: 0, du: -0.6 };
}
// A block's share of crown, from its 4 × 4 samples, and the clump that covers most of it.
function canopyIn(x, u, w, h) {
  let n = 0, inside = 0, hit = null;
  for (let sy = 0; sy < 4; sy++) for (let sx = 0; sx < 4; sx++) {
    const at = crownAt(x + (sx - 1.5) / 4 * w, u + (sy - 1.5) / 4 * h);
    n++;
    if (at) { inside++; hit = at; }
  }
  return { share: inside / n, hit };
}
// A block's share of a far stem, from its 4 × 4 samples.
function farIn(x, u, w, h) {
  let n = 0, inside = 0, stem = null;
  for (let sy = 0; sy < 4; sy++) for (let sx = 0; sx < 4; sx++) {
    const s = farStemAt(x + (sx - 1.5) / 4 * w, u + (sy - 1.5) / 4 * h);
    n++;
    if (s) { inside++; stem = s; }
  }
  return { share: inside / n, stem };
}

// What full tone cell of the stills lies in front at (x, u), where the frost may lay a cell of its own (wait.js): a
// cell that sinks into what lies under it would be replaced by a frost cell, not frosted, so only a full one counts.
// `{what, stem, across}`: `stone` or `moss` on the stone (its moss cushions), `floor` (the moss of the floor), `bark`
// (a stem's body, `stem` the stem and `across` −1…1 over it); null for a sinking edge, bare air or nothing. Front to
// back as the stills lie: the stone, then the near stem, then the stems' still (a stem, the nearest over the farther,
// or the floor).
function fullAt(x, u) {
  if (stoneIn(x, u) < 1) {
    if (smooth(STONE.foot - 9, STONE.foot + 5, u) < 0.98) return null;
    return { what: mossOn(x, u) > 0.5 ? "moss" : "stone" };
  }
  const near = stemAt(NEAR, x, u);
  if (near) return Math.abs(near.across) < 0.9 ? { what: "bark", stem: NEAR, across: near.across } : null;
  if (nearBranch(x, u) && branchAt(x, u) !== null) return null;
  let front = null;
  for (const s of STEMS.slice().sort((a, b) => b.foot - a.foot)) {
    const at = stemAt(s, x, u);
    if (!at) continue;
    const crowned = u > 420 && crownAt(x, u) ? 0 : 1;
    const cover = stemCover(s, x, u) * smooth(s.foot - 3, s.foot + 4, u) * crowned;
    if (cover > 0.02) front = { s, at, cover };
  }
  if (front) {
    return front.cover >= 0.98 && Math.abs(front.at.across) < 0.9
      ? { what: "bark", stem: front.s, across: front.at.across } : null;
  }
  if (u > 120) return null;
  return floorCover(x, u) * smooth(0, 40, x) >= 0.98 ? { what: "floor" } : null;
}

// ---- the drawers ---------------------------------------------------------------------------------------------------
// The air's tones from the canvas's top down, [u, tone]: under the crowns, a mist band low between the far stems' feet,
// dark again at the floor. The field under everything is the air's dark ink alone, so the ground under the text is dark
// at every hour and the field's edge past the canvas never shows (`UNDER` is 0); the mist itself, `airTone`, feeds
// only the crowns' still, which lays it over the canvas, fading toward the text.
const AIR = [[HEIGHT, 0.03], [500, 0.06], [320, 0.14], [180, 0.24], [110, 0.31], [70, 0.24], [0, 0.06]];
function airTone(u) {
  for (let k = 1; k < AIR.length; k++) {
    if (u >= AIR[k][0]) return mix(AIR[k][1], AIR[k - 1][1], (u - AIR[k][0]) / (AIR[k - 1][0] - AIR[k][0]));
  }
  return AIR[AIR.length - 1][1];
}
const UNDER = 0;                                        // the field's share of the mist

// 1: the air, one toned field from the canvas's top over the whole scene, on past the canvas under the text.
function drawAir(g, S) {
  g.tone({
    name: "air", from: "top", length: HEIGHT / 3, surface: S.air,
    tones: AIR.map(([u, tone]) => [(HEIGHT - u) / HEIGHT, tone * UNDER]),
  });
}

// 8: the crowns and the air under them, a still in steps of 2 over the canvas: the air's mist, denser low and round the
// core, thinner up among the stems, in slow horizontal drifts, fading toward the text through dots to the field's
// dark; and high up the crowns, one closed mass of clumps with their tops lit in dots, its underside of hanging tufts
// standing in the air as dots by the share of its block it covers, and the gap cut out of it with a hard rim.
function mistTone(x, u) {
  const drift = 0.07 * fbm(x / 70 + 3, u / 16) + 0.03 * fbm(x / 22, u / 7 + 5);
  const core = 0.06 * Math.exp(-Math.hypot((x - FIRE_X) / 1.4, u - PLACE.fire.u - 30) / 70);
  return Math.max(0, airTone(u) + drift + core);
}
function drawCanopy(g, S) {
  g.toneStill("canopy", { step: 2 }, (f) => {
    eachCell(f, (i, j, x, u) => {
      // Toward the text the mist thins to the field's dark through dots, over about 40 pt from the canvas's edge.
      const open = smooth(0, 44, x);
      const air = open > h2(x * 1.31, u * 0.77) ? { surface: S.air, tone: mistTone(x, u) * (0.6 + 0.4 * open) }
        : { surface: S.air, tone: 0 };
      if (u < 420) { f.tone(i, j, air); return; }
      const { share, hit } = canopyIn(x, u, f.cell.width, f.cell.height);
      // The crowns thin toward the text too, more along its top lines.
      const thin = smooth(0, 44, x) * (1 - 0.6 * smooth(90, 20, x) * smooth(520, 600, u));
      // Round the gap the crowns stop at a hard rim of needle tufts reaching in (`gapIn`): a block is crown or sky by
      // its middle alone, so no dotted halo stands round the hole; the sky's still under the crowns, and the moon and
      // the stars in it, show only in the hole.
      const gap = u > 480 ? gapIn(x, u) : 9;
      if (gap < 1) return;
      // Its rim is a narrow band in which the needles and the sky take every other block, a checker of the two, so the
      // hole is cut in the grain everything else is drawn in and not with a line.
      if (gap < GAP_RIM && (i + j) % 2 === 0) return;
      if (gap < 1.8) { f.tone(i, j, { surface: S.canopy, tone: crownTone(crownAt(x, u) || { c: CANOPY_SHADE, k: 0.5, dx: 0, du: -0.6 }, x, u) }); return; }
      // The mass is closed: only its underside sinks into the air by the share of its block it covers, and toward the
      // text it thins through dots.
      if (!hit || share * thin <= h2(x * 0.71, u * 1.37)) { f.tone(i, j, air); return; }
      f.tone(i, j, { surface: S.canopy, tone: crownTone(hit, x, u) });
    });
  });
}
// A crown's tone at (x, u) of its tuft `hit`: each tuft lit along its top and its right, where the crowns open to the
// sky, dark beneath where the next tuft overhangs it; the clump as a whole darker low; needles in dots; the far clumps
// dim.
function crownTone(hit, x, u) {
  const c = hit.c;
  const top = smooth(-0.35, 0.75, hit.du + 0.35 * hit.dx) * smooth(1.05, 0.45, hit.k);
  const rim = smooth(0.6, 0.98, hit.k) * smooth(-0.2, 0.6, hit.du + 0.5 * hit.dx);
  const whole = smooth(c.u - c.R * 0.5, c.u + c.R * 0.4, u);
  const needles = vnoise(x / 1.2 + c.seed, u / 2.4);
  return clamp((0.03 + 0.3 * top + 0.14 * rim + 0.1 * whole + 0.2 * (needles - 0.5)) * (1 - 0.55 * c.far), 0.01, 0.5);
}

// 9: the far stems in the mist, a still in steps of 2: pale with distance, sinking into the air upward and toward the
// text, each edge by the share of its block it covers.
function drawFarStems(g, S) {
  g.toneStill("far-stems", { step: 2 }, (f) => {
    eachCell(f, (i, j, x, u) => {
      if (u < 70 || u > 520) return;
      const { share, stem } = farIn(x, u, f.cell.width, f.cell.height);
      if (share <= 0) return;
      const tone = 0.1 + 0.1 * stem.pale + 0.06 * smooth(160, 420, u) + 0.03 * fbm(x / 3, u / 20);
      lay(f, i, j, S.far, tone, share * (1 - 0.75 * smooth(200, 500, u)) * smooth(68, 84, u) * smooth(0, 40, x) * (0.3 + 0.7 * smooth(-6, 90, x)));
    });
  });
}

// The lantern's branch: a dead stub of the stem right of the crystal, as a spruce keeps its lower branches dry and bare
// long after their needles are gone, running out a little rising to the right and thinning to the hook, with a twig
// off it; its top lit from the gap. Its tone at (x, u), or null off it.
const BRANCH = [
  { a: [LANTERN.x - 11.5, LANTERN.u + 4.5], b: [LANTERN.x + 3, LANTERN.u + 0.4], r0: 1.4, r1: 0.65 },
  { a: [LANTERN.x - 5.5, LANTERN.u + 2.6], b: [LANTERN.x - 3.5, LANTERN.u + 7.5], r0: 0.6, r1: 0.45 },
];
// The box the branch lies in, which the stills read it in.
const nearBranch = (x, u) => x > LANTERN.x - 14 && x < LANTERN.x + 6 && u > LANTERN.u - 5 && u < LANTERN.u + 11;
function branchAt(x, u) {
  for (const s of BRANCH) {
    const dx = s.b[0] - s.a[0], du = s.b[1] - s.a[1], n = dx * dx + du * du;
    const t = clamp(((x - s.a[0]) * dx + (u - s.a[1]) * du) / n, 0, 1);
    const cx = s.a[0] + dx * t, cu = s.a[1] + du * t, r = mix(s.r0, s.r1, t);
    if (Math.hypot(x - cx, u - cu) > r) continue;
    return clamp(0.08 + 0.4 * smooth(-r, r, u - cu) + 0.06 * (vnoise(x / 1.3, u) - 0.5), 0.02, 0.6);
  }
  return null;
}

// 10: the stems and the floor, a still in single points; at dusk a low warm rim on the stems' left flank; and the
// lantern's branch.
function drawStems(g, S) {
  g.toneStill("stems", {}, (f) => {
    eachCell(f, (i, j, x, u) => {
      const branch = nearBranch(x, u) ? branchAt(x, u) : null;
      if (branch !== null) { lay(f, i, j, S.bark, branch, 1); return; }
      // The gap's rim of needles reaching in, in single points, over the sky and the moon behind them.
      if (u > 500 && gapNeedle(x, u)) { f.tone(i, j, { surface: S.canopy, tone: 0.06 + 0.08 * vnoise(x / 1.5, u / 1.5) }); return; }
      // The stems, the nearer over the farther (the list runs far to near by foot).
      let laid = false;
      for (const s of STEMS.slice().sort((a, b) => b.foot - a.foot)) {
        const at = stemAt(s, x, u);
        if (!at) continue;
        let tone = barkTone(s, x, u, at.across);
        // A dark point along each edge, so the trunk stands off the air.
        if (Math.abs(at.across) > 1 - 1.2 / at.half) tone = 0.02;
        const root = smooth(s.foot - 3, s.foot + 4, u);
        // Up in the crowns the stem goes in behind the lower clumps.
        const crowned = u > 420 && crownAt(x, u) ? 0 : 1;
        // A low rim on the left flank, in an ink only the dusk gives: the setting sun's last light under the crowns.
        const flank = smooth(-0.95, -0.82, at.across) * smooth(-0.45, -0.7, at.across) * smooth(320, 40, u);
        const surface = flank > 0.2 ? S.rim : S.bark;
        if (flank > 0.2) tone = 0.15 + 0.7 * flank * (0.7 + 0.3 * vnoise(x / 1.4, u / 7));
        if (lay(f, i, j, surface, tone, stemCover(s, x, u) * root * crowned)) laid = true;
      }
      if (laid || u > 120) return;
      const cover = floorCover(x, u) * smooth(0, 40, x);
      if (cover > 0.02) lay(f, i, j, S.moss, floorTone(x, u), cover);
    });
  });
}

// 12: the near stem, the one he comes in behind: dark, close, sharp, its left side taking the core's light.
function drawNearStem(g, S) {
  g.toneStill("near-stem", {}, (f) => {
    eachCellIn(f, NEAR.x - NEAR.w, WIDTH, 0, HEIGHT, (i, j, x, u) => {
      const at = stemAt(NEAR, x, u);
      if (!at) return;
      let tone = barkTone(NEAR, x, u, at.across) * 0.6;
      // A faint lit side a few points in from its left edge, so it is a round stem and not a bar.
      const rim = smooth(-0.92, -0.8, at.across) * smooth(-0.5, -0.7, at.across);
      tone += 0.16 * rim * (0.6 + 0.4 * vnoise(x / 1.5, u / 9));
      if (at.across < -1 + 1.2 / at.half) tone = 0.02;
      lay(f, i, j, S.bark, tone, 1);
    });
  });
}

// The stone's tone at (x, u): its round face softly lit from the sky above, mottled with lichen.
function stoneTone(x, u) {
  const b = STONE;
  const dx = (x - b.x) / b.rx, du = Math.max(0, (u - b.foot) / b.h);
  const nz = Math.sqrt(Math.max(0, 1 - Math.min(1, dx * dx * 0.8 + du * du * 0.9)));
  const n = norm([dx * 1.1, 0.3 + du * 1.4, nz * 0.8]);
  const up = Math.max(0, n[1] * 0.85 + n[2] * 0.25);
  const mottle = 0.06 * fbm(x / 5 + b.seed * 3, u / 4) + 0.03 * fbm(x / 1.6, u / 1.6);
  return clamp(0.08 + 0.42 * Math.pow(up, 1.4) + mottle, 0.02, 0.7);
}
// How much moss lies at (x, u) of the stone: on its faces that turn up and down its flanks in cushions, never on the
// bare top round the root, where the crystal stands.
function mossOn(x, u) {
  const d = Math.hypot((x - ROOT_X) / 1.4, u - PLACE.root.u);
  const bare = smooth(5, 16, d);
  const patch = fbm(x / 7 + 3, u / 4) * 0.55 + 0.2 * fbm(x / 2.5, u / 2) + 0.45 * smooth(STONE.foot + STONE.h * 0.6, STONE.foot, u);
  return clamp((patch + 0.3) * bare, 0, 1);
}

// 13: the stone and its moss, a still in single points: bare and smooth round the root, moss in dots over its faces
// and down its flanks, sinking into the floor at its foot.
function drawStone(g, S) {
  g.toneStill("stone", {}, (f) => {
    const w = f.cell.width;
    const box = PLACE.stoneBox;
    eachCellIn(f, box.x0, box.x1, box.u0, box.u1, (i, j, x, u) => {
      const k = stoneIn(x, u);
      if (k >= 1) return;
      const cover = smooth(STONE.foot - 9, STONE.foot + 5, u);
      let tone = stoneTone(x, u);
      // A pale lip a point wide along its top, a dark point down its flanks.
      if (stoneIn(x, u + w) >= 1 && u > STONE.foot + STONE.h * 0.35) tone = Math.min(0.85, tone + 0.18);
      else if (stoneIn(x - w, u) >= 1 || stoneIn(x + w, u) >= 1) tone = 0.03;
      // Moss in cushions: each a rounded mound, its top catching the light in pale dots, dark under its lip.
      const moss = mossOn(x, u);
      if (moss > 0.5) {
        const depth = moss - mossOn(x, u + 1.5 * w);         // how much the cushion falls away above: its lit top
        const tuft = vnoise(x / 1.3, u / 1.1);
        const t = 0.14 + 0.32 * smooth(0.5, 0.85, moss) + 1.6 * Math.max(0, depth) + 0.1 * (tuft - 0.5)
          - 0.12 * Math.max(0, -depth * 3);
        lay(f, i, j, S.moss, clamp(t, 0.04, 0.85), cover);
        return;
      }
      lay(f, i, j, S.stone, tone, cover);
    });
  });
}

// 15: the sunbeams by day, a lift loop in steps of 4: shafts falling slant through the crowns from the upper right,
// dithered, shimmering slowly as the boughs move, fading with the cloud cover.
const BEAM_FRAMES = 48;
const BEAM = norm([-0.32, -1, 0]);
function drawSunbeams(g, S) {
  g.toneLoop("sunbeams", { seconds: 8, every: 4, step: 4, lift: true }, (f, k) => {
    const turn = k / BEAM_FRAMES * TAU;
    eachCell(f, (i, j, x, u) => {
      if (u > 500 || u < 12 || x < 30 || x > NEAR.x - NEAR.w * 0.75) return;
      // Across the beams and along them.
      const across = x * -BEAM[1] + u * BEAM[0], along = -(x * BEAM[0] + u * BEAM[1]);
      const band = vnoise(across / 16 + 4, 1.5);
      const shimmer = vnoise3(across / 7, along / 90 + Math.cos(turn) * 0.4, Math.sin(turn) * 0.4);
      const strength = smooth(0.65, 0.84, band) * (0.45 + 0.55 * shimmer);
      const fall = smooth(520, 400, u) * (0.55 + 0.45 * smooth(0, 140, u)) * smooth(30, 130, x);
      const tone = 0.6 * strength * fall;
      if (tone > 0.07) f.tone(i, j, { tone });
    });
  }).when("day").follows({ what: "lift", of: "cover", line: [[0, 1], [1, 0.12]], inertia: 2 });
}

// 16: the core, the fire at rest: the lantern's flame low and flickering gently behind the glass as the lantern swings,
// and the light it sheds lying faintly on the floor under it. Its light reaches the crystal's side, the nearest stems
// and, from the floor, him, through their `takes` and `lit`. Every 2 ticks, so its swing is the question's, frame for
// frame. While someone waits its light sinks to a floor and stays there (C11): the light the glass and the pool give
// the wood (their surfaces' feed to the glow, `S.core` and `S.climb`, which no other layer draws in) sinks, while the
// glass and its flame are drawn as bright and flicker on, so the lantern is never out; the question's light is
// surfaces of its own (`S.flame`, `S.flare`), so the floor never dims it.
const WAIT_LIGHT = [[0, 1], [5, 1], [45, 0.55]], WAIT_INERTIA = 6;
function drawCore(g, S) {
  g.toneLoop("core", { seconds: 8, every: 2 }, (f, k) => {
    const flicker = 0.5 + 0.5 * vnoise(Math.cos(k / 96 * TAU * 4) * 1.4 + 2, Math.sin(k / 96 * TAU * 4) * 1.4);
    pool(f, S.climb, 0.32 + 0.06 * flicker);
    lantern(f, S, 2 * k, { glass: S.core, tone: 0.6 + 0.1 * flicker, flame: S.core, height: 2.6 + 0.6 * flicker,
      shine: S.climb });
  }).follows({ what: "emit", of: "waited", line: WAIT_LIGHT, inertia: WAIT_INERTIA });
}

const FLAME_FRAMES = 24, BEATS = 12;

// The lantern, a hurricane lantern hanging from its hook by its wire bail, swinging a few degrees as a pendulum at
// `tick`: from the hook down, the bail's arch to its pivots on the two side tubes, the vented top and its chimney, the
// pear-shaped glass globe with two guard wires before it and the flame inside on its wick, and the fount at its foot.
// The frame is dark metal, its edges catching the glass's light; the glass is lit from within, brightest round the
// flame. `look`: {glass, tone, flame, height, shine, halo, haloCover, haloSpread, haloTone, beat}, `shine` the frame's
// edges facing the glass, `haloSpread` how far the halo reaches (3.5 pt to a share of about a third), `haloTone` the
// halo's tone at the beat's peak (without it, 0.4 and half the beat over it).
function lantern(f, S, tick, look) {
  // At a point a tone cell, a few degrees' swing is under a point at the glass: the lantern is not turned, which would
  // break its small shapes into other cells every frame, but carried whole a point to each side at the swing's ends,
  // its bail leaning from the hook to it.
  const shift = Math.round(LANTERN.reach * Math.sin(LANTERN.sway * Math.sin(tick / LANTERN.period * TAU)));
  const beat = look.beat === undefined ? 1 : look.beat;
  // The frame in the stone's grey, which takes a little of the light as tin and iron do; where it faces the glass (the
  // top's underside, the tubes' inner edges, the fount's shoulder) it catches the glass's warm light.
  const frame = S.stone, shine = look.shine;
  eachCellIn(f, LANTERN.x - 16, LANTERN.x + 16, LANTERN.u - 34, LANTERN.u + 10, (i, j, x, u) => {
    // Across the lantern (X) and down from the hook (Y), as it hangs now.
    const Y = LANTERN.u - u, X = x - LANTERN.x - shift * clamp(Y / 6.8, 0, 1);
    const ax = Math.abs(X);
    // The bail: a wire arching from the hook down to its pivots on the side tubes.
    if (Y > -0.6 && Y < 6.8 && Math.abs(ax - 4.3 * Math.sqrt(clamp(Y / 6.8, 0, 1))) < 0.55) {
      f.tone(i, j, { surface: frame, tone: 0.45 + 0.15 * smooth(-1, 1, -X) }); return;
    }
    // The chimney and the vented top, a low cone.
    if (Y >= 4.6 && Y < 5.8 && ax <= 1.3) { f.tone(i, j, { surface: frame, tone: 0.35 }); return; }
    if (Y >= 5.8 && Y < 7.9 && ax <= 1.6 + (Y - 5.8) * 0.9) {
      f.tone(i, j, Y > 7.1 ? { surface: shine, tone: 0.68 } : { surface: frame, tone: 0.3 + 0.2 * smooth(1, -2, X) }); return;
    }
    // The side tubes, from the top down to the fount.
    if (Y >= 6.6 && Y < 16 && ax > 3.9 && ax <= 4.9) {
      f.tone(i, j, ax < 4.4 ? { surface: shine, tone: 0.55 } : { surface: frame, tone: 0.3 }); return;
    }
    // The fount, round-shouldered, its top lit by the glass above it.
    if (Y >= 15.2 && Y <= 18.6 && ax <= 4.8 - 1.2 * smooth(17.4, 18.6, Y) - 0.8 * smooth(15.8, 15.2, Y)) {
      f.tone(i, j, Y < 16.2 ? { surface: shine, tone: 0.7 } : { surface: frame, tone: 0.2 + 0.2 * smooth(1.5, -3, X) }); return;
    }
    // The globe, narrow at its collar, round below its middle.
    if (Y >= 7.9 && Y < 15.2) {
      const t = (Y - 7.9) / 7.3;
      const half = 2.1 + 1.4 * Math.sin(Math.PI * Math.min(1, 0.1 + t * 1.05));
      if (ax <= half) {
        // Two guard wires before the glass, its light dimmed behind them, in its lower two thirds.
        const wire = t > 0.3 && Math.abs(ax - 1.75) < 0.45 ? 0.55 : 1;
        // The flame on its wick, a small teardrop; round it the glass lit from within, dimmer toward its edge.
        const fy = 13.6 - Y, fx = X / (0.8 + 0.25 * look.height * smooth(0, look.height, fy));
        const tip = fy / look.height;
        if (fy >= -0.6 && tip <= 1 && fx * fx + Math.max(0, tip) * 0.4 < 1 - tip * tip * 0.7) {
          f.tone(i, j, { surface: look.flame, tone: clamp(beat, 0, 1) }); return;
        }
        const near = Math.exp(-Math.hypot(X, (Y - 12.4) * 0.8) / 3.4);
        f.tone(i, j, { surface: look.glass,
          tone: clamp(wire * look.tone * beat * (0.72 + 0.45 * near) - 0.06 * smooth(0.7, 1, ax / half), 0, 1) });
        return;
      }
    }
    // The glass's halo, warm dots round it under the question, red under the urgency.
    if (look.halo) {
      const d = Math.hypot(X, (Y - 11.5) * 0.75);
      // Thinning to nothing 16 pt out, inside the box the lantern is drawn in, so the halo never shows its edges.
      const cover = clamp(look.haloCover * beat * Math.exp(-(d - 4) / (look.haloSpread || 3.5)) * smooth(16, 11, d), 0, 0.8);
      const tone = look.haloTone === undefined ? 0.4 + 0.5 * beat : look.haloTone * beat;
      if (d > 3.5 && cover > 0.13) f.tone(i, j, { surface: look.halo, tone, coverage: cover });
    }
  });
}
// The lantern's light on the floor under it: warm dots on the moss in a wide soft pool, thinning to nothing at the
// stone's foot line; he stands in its thin upper edge, so a dot or two of it lies on his boots as the light would.
// The pool's middle under the lantern, its spread, how high on the floor it lies, the least cover it lays a dot at and
// the most strength it is given (the urgency's beat at its peak); `POOL.left`, the furthest left a dot of it can lie,
// which the frost keeps clear of. It lies up to the stone's foot line, so his feet stand in it, a little up from its
// near edge.
const POOL = { x: LANTERN.x - 2, spread: 26, top: STONE.foot - 2, least: 0.06, strongest: 0.95 };
POOL.left = POOL.x - POOL.spread * Math.sqrt(Math.log(POOL.strongest * 1.25 / POOL.least));
// `wide`: {right, most}, a pool spreading further right of the lantern, toward the near stem and away from the frost,
// and thicker at its middle: the urgency's.
function pool(f, surface, strength, wide) {
  const cx = POOL.x, right = wide ? wide.right : POOL.spread, most = wide ? wide.most : 0.55;
  eachCellIn(f, cx - 40, cx + (wide ? 2.2 * right : 40), 0, POOL.top - 0.5, (i, j, x, u) => {
    if (stoneIn(x, u) < 1) return;
    const spread = Math.exp(-Math.pow((x - cx) / (x < cx ? POOL.spread : right), 2)) * smooth(0, 4, u)
      * smooth(POOL.top, POOL.top - 5, u);
    const cover = clamp(strength * spread * (0.75 + 0.5 * vnoise(x / 3, u / 1.5)), 0, most);
    if (cover > POOL.least) f.tone(i, j, { surface, tone: clamp(0.25 + 0.6 * cover, 0, 1), coverage: cover });
  });
}

// The fire's light climbing the stems: on the face of each stem turned to the fire, warm dots, dense near the fire and
// on the nearest stems, thinning with the distance along the stem from the lantern's height, up and down, and with each
// stem's distance to a few dots and to none, never a hard top.
function climbStems(f, surface, strength, reach, most = 0.6, side = -0.3) {
  const r = PLACE.fire;
  for (const s of STEMS) {
    const away = Math.abs(s.x - r.x);
    // The two stems beside the fire take it; the ones across the crystal none, so no dot of it lies over the druse.
    const near = Math.exp(-Math.pow(away / 45, 2));
    if (strength * near < 0.12) continue;
    eachCellIn(f, s.x - s.w * 1.4, s.x + s.w * 1.4, s.foot, r.u + reach, (i, j, x, u) => {
      const at = stemAt(s, x, u);
      if (!at) return;
      // The face turned to the fire: across −1…1 toward it.
      const toward = at.across * Math.sign(r.x - s.x);
      if (toward < side) return;
      const high = Math.abs(u - r.u);
      const fall = Math.exp(-high / (reach * 0.35)) * smooth(reach, reach * 0.4, high);
      const cover = clamp(strength * near * fall * smooth(side, 0.7, toward), 0, most);
      if (cover < 0.06) return;
      f.tone(i, j, { surface, tone: clamp(0.3 + 0.55 * cover, 0, 1), coverage: cover });
    });
  }
}
const SPARKS = (() => {
  const r = mulberry(31), out = [];
  for (let n = 0; n < 26; n++) out.push({ x: (r() - 0.5) * 12, phase: r(), lean: (r() - 0.5) * 22, rise: 40 + 40 * r() });
  return out;
})();
// The urgency's sparks, rising from `from` {x, u}, `spread` times as wide as their own spread, `rise` times as high.
function sparks(f, S, k, from, spread, rise) {
  for (const sp of SPARKS) {
    const t = (k / BEATS + sp.phase) % 1;
    const x = from.x + spread * (sp.x + sp.lean * t * t), u = from.u + rise * sp.rise * t;
    const i = Math.floor(x / f.cell.width), j = Math.floor((HEIGHT - u) / f.cell.height);
    if (i < 0 || j < 0 || i >= f.columns || j >= f.rows) continue;
    f.tone(i, j, { surface: S.spark, tone: clamp(1 - t, 0.25, 1) });
  }
}

// 19: the flame, one at a time. While the agent asks, the lantern's flame rises and brightens behind the glass, the glass
// blazes and warm dots ring it, its light lies brighter on the floor under it and climbs the nearest stems. When the
// question is urgent it burns red, beating once a second and never below a floor, sparks rising from its chimney; the
// red and the beat lie in the lantern's own halo and in its pool on the floor, while its light on the stems stays the
// question's amber climb, so the urgency never reads as trunks on fire.
// The question's climb up the stems: how strong, how far over the lantern, flickering with the flame.
const ASKING_CLIMB = { strength: 0.9, reach: 170 };
// The urgency's red pool, wider to the right and thicker than the question's, and its red halo's reach round the glass.
const URGENT_POOL = { right: 60, most: 0.8 }, URGENT_HALO = 8;
function drawFlame(g, S) {
  // Both loops are the lantern's swing long, so it swings on unbroken from the calm into the question and the urgency.
  g.toneLoop("flame-urgent", { seconds: 2, every: 2 }, (f, k) => {
    const pulse = 0.5 + 0.5 * Math.cos(k / BEATS * TAU);
    const beat = 0.75 + 0.25 * pulse;
    // Red, not amber: the glass held low in the urgency's ramp, between its red and its flame, the flame alone hot
    // at the beat; the stems keep the question's amber, as it flickers, and the floor under the lantern takes the red,
    // its dots thickening on each beat.
    const flicker = 0.92 + 0.08 * vnoise(Math.cos(k / FLAME_FRAMES * TAU) * 2 + 5, Math.sin(k / FLAME_FRAMES * TAU) * 2);
    climbStems(f, S.flare, ASKING_CLIMB.strength * flicker, ASKING_CLIMB.reach);
    pool(f, S.alarm, POOL.strongest * beat, URGENT_POOL);
    lantern(f, S, 2 * k, { glass: S.urgent, tone: 0.5, flame: S.urgent, height: 5.2 * beat, shine: S.flare, halo: S.spark,
      haloCover: 1.3, haloSpread: URGENT_HALO, haloTone: 0.62, beat });
    sparks(f, S, k, { x: LANTERN.x, u: LANTERN.u - 4 }, 0.7, 1);
  }).either("flame").when("urgent");
  g.toneLoop("flame-asking", { seconds: 2, every: 2 }, (f, k) => {
    const flicker = 0.92 + 0.08 * vnoise(Math.cos(k / FLAME_FRAMES * TAU) * 2 + 5, Math.sin(k / FLAME_FRAMES * TAU) * 2);
    climbStems(f, S.flare, ASKING_CLIMB.strength * flicker, ASKING_CLIMB.reach);
    pool(f, S.flare, 0.7 * flicker);
    lantern(f, S, 2 * k, { glass: S.flame, tone: 0.9 * flicker, flame: S.flame, height: 4.6 * flicker, shine: S.flare,
      halo: S.flameNear, haloCover: 0.7 });
  }).either("flame").when("asking");
}
