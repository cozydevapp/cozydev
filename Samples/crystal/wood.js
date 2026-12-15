// The wood: the air and its mist, the crowns high up, the far stems in the mist, the stems, the near stem he comes in
// behind, the floor, the mossy stone, the sunbeams by day, the fire at rest (the core) and the question's flame, in the
// lantern, the campfire or on the shelf; and the places the other sources stand on.
//
// Things come out of the dark through dots: the air is a weave of two inks far apart; the far stems and the crowns are
// stills in steps of 2 whose edges sink by the share of their block they cover; the stems are smooth near the core and
// sink into dots upward and inward, toward the text; the stone is smooth on top, where the core warms it, and sinks
// into moss and dark. No moonlight is drawn into a still: the moon's light is a lift of its own (Task 7), so a new moon
// leaves the core alone to light the wood.

// ---- the fire ------------------------------------------------------------------------------------------------------
// Where the fire burns, three ways to choose from (`cozy.value("fire")`): `lantern`, a hurricane lantern hanging from a
// dead stub branch of the stem right of the crystal, level with a grown crystal's top; `campfire`, a small fire in a
// ring of fieldstones on the floor at the stone's right foot, where he stands warming himself; and `shelf`, the
// ember on a shelf of the stone's right flank (Task 4a), kept to compare.
const FIRE = cozy.value("fire", "lantern");
if (!["lantern", "campfire", "shelf"].includes(FIRE)) {
  throw new Error("wood: the fire is a lantern, a campfire or a shelf, not " + JSON.stringify(FIRE));
}

// ---- the stone -----------------------------------------------------------------------------------------------------
// A rounded granite boulder low in the strip, its foot in the floor, its crown a little flattened.
const STONE = { x: 126, foot: 14, rx: 58, h: 60, lean: -0.12, seed: 4 };
// The shelf on its right shoulder, a lower step of the same rock, where the fire sits in `shelf`: its middle, half width
// and top. The lantern and the campfire leave the stone its dome.
const SHELF = { x: 178, rx: 14, top: 44 };
// How far (x, u) lies inside the stone, the outline ragged; under 1 is inside. Under the foot it goes on a little
// into the floor, drawing in.
function stoneIn(x, u) {
  const b = STONE;
  const rag = 1 + 0.08 * fbm(x / 13 + b.seed, u / 11) + 0.03 * fbm(x / 3.5 + b.seed, u / 3);
  if (u >= b.foot) {
    const du = (u - b.foot) / b.h;
    const dx = (x - b.x - b.lean * b.rx * du) / b.rx;
    const dome = Math.pow(Math.abs(dx), 2.1) + Math.pow(du, 2.3);
    // The shelf: nearly flat on top, rounding over at its outer edge into the dome's flank.
    if (FIRE !== "shelf") return dome * rag;
    const sx = (x - SHELF.x) / SHELF.rx, su = (u - b.foot) / (SHELF.top - b.foot);
    const shelf = Math.pow(Math.abs(sx), 2.6) + Math.pow(su, 4);
    return Math.min(dome, shelf) * rag;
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
const ROOT_X = 122;
// The lantern's hook on its branch, and how it hangs: how far it swings to each side, in what time (ticks), and how
// far below the hook its glass hangs. A lantern on a short bail swings as a pendulum of about a metre would, once in 2 s
// (2π√(l/g)), a few degrees in the wood's still air; 2 s is the question's loop, so its frames meet the calm's.
const LANTERN = { x: 190, u: 167, sway: 3 * Math.PI / 180, period: 48, reach: 12 };
// The campfire's ring of fieldstones on the floor at the stone's right foot, left of where he stands: its middle, half
// width across and half depth (seen from a little above, the ring is a flat ellipse).
const RING = { x: 166, u: 6.5, rx: 12, ru: 3.4 };
// The fire (the core and the flame), beside the crystal and toward where he stands, so its light reaches him and the
// grown form, at every angle of its turn, stands clear of it: the flame in the lantern's glass, the fire in the ring,
// or the ember on the shelf.
const FIRE_AT = { lantern: { x: LANTERN.x, u: LANTERN.u - 12 }, campfire: { x: RING.x, u: RING.u }, shelf: null }[FIRE];
const FIRE_X = FIRE_AT ? FIRE_AT.x : SHELF.x;
const PLACE = {
  root: { x: ROOT_X, u: stoneTopAt(ROOT_X) },
  fire: FIRE_AT || { x: FIRE_X, u: stoneTopAt(FIRE_X) },
  stoneTop: (x) => stoneTopAt(x),
  stoneBox: { x0: STONE.x - STONE.rx - 2, x1: FIRE === "shelf" ? SHELF.x + SHELF.rx + 4 : STONE.x + STONE.rx + 4,
    u0: STONE.foot - 10, u1: STONE.foot + STONE.h + 4 },
  // The gap in the crowns, facing the moon's highest stand; everything bright in it lies in the strip's right 150 pt
  // (C4). Task 7 cuts it.
  gap: { x0: 150, x1: 236, u0: 548, u1: 646 },
  // He comes in from the window's right edge behind the near stem and stands right of the stone (his feet).
  manEnters: { x: 262, u: 10 },
  manStands: { x: 206, u: 12 },
};
// Where his light comes from, in the window (x right, y up, z toward the eye), from the middle of his box at (206, 23):
// `fire`, the side of him that takes the fire's warm light, and `key`, the light he is shaded by, the fire's and the
// gap's above it together (visit.js). The shelf's are Task 4b's, toward (178, 55); the lantern hangs above him and a
// little to his left; the campfire burns low at his left.
PLACE.manLight = {
  shelf: { fire: norm([-0.66, 0.75, 0.3]), key: norm([-0.5, 0.72, 0.48]) },
  lantern: { fire: norm([-0.13, 0.95, 0.3]), key: norm([-0.2, 0.85, 0.48]) },
  campfire: { fire: norm([-0.95, -0.12, 0.3]), key: norm([-0.62, 0.42, 0.55]) },
}[FIRE];
// Where a grown form can reach: up from the root, leaning outward to each side.
PLACE.crystalBox = { x0: ROOT_X - 46, x1: ROOT_X + 46, u0: PLACE.root.u - 2, u1: PLACE.root.u + 118 };

// ---- the stems -----------------------------------------------------------------------------------------------------
// The stems between the far wood and the stone: middle x at the foot, width, foot, lean (pt across over the height),
// and for three of them the height where they run up into a clump of their own and its size.
const STEMS = [
  { x: 42, w: 14, foot: 36, lean: 3, seed: 1 },
  { x: 86, w: 20, foot: 26, lean: -4, seed: 2, crown: 468, crownR: 28 },
  { x: 176, w: 10, foot: 52, lean: 2, seed: 3, crown: 446, crownR: 22 },
  { x: 210, w: 16, foot: 38, lean: -2, seed: 5, crown: 496, crownR: 30 },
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
  return clamp(Math.max(1 - 0.82 * up - 0.35 * inward, carried), 0.1, 1);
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
// The crowns close high up as separate clumps of boughs, each a lumpy mass of tufts of its own size, the air showing
// between them; some far back, darker and sinking into the mist, the near ones over them. Three clumps sit where the
// stems that carry them run up into them.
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
  // Rows broken: each clump's height and size its own, the far ones higher and smaller on the whole.
  for (let n = 0; n < 30; n++) {
    const far = r();
    const x = -14 + r() * (WIDTH + 28), u = 470 + 170 * r() + 30 * far;
    const R = (10 + 26 * Math.pow(r(), 1.3)) * (1 - 0.35 * far);
    out.push(makeClump(r, x, u, R, far, n * 3.7 + 1));
  }
  for (const s of STEMS) {
    if (!s.crown) continue;
    const mid = s.x + s.lean * (s.crown - s.foot) / HEIGHT + 0.8 * fbm(s.crown / 60, s.seed);
    out.push(makeClump(r, mid + s.lean * 2, s.crown + s.crownR * 0.3, s.crownR, 0, 90 + s.seed));
  }
  out.sort((a, b) => b.far - a.far || b.u - a.u);      // the far drawn first, the near and low over them
  return out;
})();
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
// The clump in front at (x, u) and its tuft.
function crownAt(x, u) {
  let hit = null;
  for (const c of CROWNS) {
    const at = crownIn(c, x, u);
    if (at) { at.c = c; hit = at; }
  }
  return hit;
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

// Whether a full tone cell of the stills lies at (x, u): the stone's body or a stem's (not a sinking edge or bare
// air), where the frost may lay a cell of its own (Task 6).
function fullAt(x, u) {
  if (stoneIn(x, u) < 0.92 && smooth(STONE.foot - 9, STONE.foot + 5, u) >= 0.98 && mossOn(x, u) <= 0.5) return true;
  const near = stemAt(NEAR, x, u);
  if (near && Math.abs(near.across) < 0.9) return true;
  for (const s of STEMS) {
    const at = stemAt(s, x, u);
    if (at && Math.abs(at.across) < 0.9 && stemCover(s, x, u) >= 0.98 && u > s.foot + 2) return true;
  }
  return false;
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
// dark; and high up the crowns, clumps with their tops lit in dots and their undersides dark, their ragged edges
// standing in the air as dots by the share of their block they cover.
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
      // The crowns thin toward the text too, more along its top lines, and the far clumps sink into the mist.
      const thin = smooth(0, 44, x) * (1 - 0.6 * smooth(90, 20, x) * smooth(520, 600, u));
      if (!hit || share * thin * (1 - 0.35 * hit.c.far) <= h2(x * 0.71, u * 1.37)) { f.tone(i, j, air); return; }
      const c = hit.c;
      // Each tuft lit along its top and its right, where the crowns open to the sky, dark beneath where the next tuft
      // overhangs it; the clump as a whole darker low; needles in dots; the far clumps dim.
      const top = smooth(-0.35, 0.75, hit.du + 0.35 * hit.dx) * smooth(1.05, 0.45, hit.k);
      const rim = smooth(0.6, 0.98, hit.k) * smooth(-0.2, 0.6, hit.du + 0.5 * hit.dx);
      const whole = smooth(c.u - c.R * 0.5, c.u + c.R * 0.4, u);
      const needles = vnoise(x / 2.1 + c.seed, u / 1.5);
      const tone = (0.03 + 0.44 * top + 0.2 * rim + 0.12 * whole + 0.12 * (needles - 0.5)) * (1 - 0.55 * c.far);
      f.tone(i, j, { surface: S.canopy, tone: clamp(tone, 0.01, 0.62) });
    });
  });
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
  { a: [178.5, 171.5], b: [LANTERN.x + 3, LANTERN.u + 0.4], r0: 1.4, r1: 0.65 },
  { a: [184.5, 169.6], b: [186.5, 174.5], r0: 0.6, r1: 0.45 },
];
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

// 10: the stems and the floor, a still in single points; at dusk a low warm rim on the stems' left flank; with the
// lantern, its branch.
function drawStems(g, S) {
  g.toneStill("stems", {}, (f) => {
    eachCell(f, (i, j, x, u) => {
      const branch = FIRE === "lantern" && x > 176 && x < 196 && u > 162 && u < 178 ? branchAt(x, u) : null;
      if (branch !== null) { lay(f, i, j, S.bark, branch, 1); return; }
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
// bare top round the root, where the crystal stands, nor round the fire on the shoulder, which warms it.
function mossOn(x, u) {
  const d = Math.hypot((x - ROOT_X) / 1.4, u - PLACE.root.u);
  const f = Math.hypot((x - FIRE_X) / 1.4, u - PLACE.fire.u);
  const bare = smooth(5, 16, d) * (FIRE === "lantern" ? 1 : smooth(6, 18, f));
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
    if (FIRE !== "campfire") return;
    eachCellIn(f, RING.x - RING.rx - 4, RING.x + RING.rx + 4, RING.u - RING.ru - 3, RING.u + RING.ru + 4,
      (i, j, x, u) => {
        const st = ringStoneAt(x, u);
        if (st) lay(f, i, j, S.stone, st.tone, 1);
      });
  });
}

// The campfire's ring: fieldstones the size of a fist or two laid round the fire, each a rounded lump lit on its top
// and dark at its foot, the far ones behind the fire, the near ones before it.
const RING_STONES = (() => {
  const r = mulberry(53), out = [];
  const n = 11;
  for (let k = 0; k < n; k++) {
    const a = (k + 0.3 * (r() - 0.5)) / n * TAU;
    out.push({ x: RING.x + Math.cos(a) * RING.rx, u: RING.u + Math.sin(a) * RING.ru, rx: 2.4 + 1.0 * r(),
      ru: 1.6 + 0.7 * r(), front: Math.sin(a) < -0.05, seed: r() * 9 });
  }
  return out.sort((p, q) => q.u - p.u);                 // the far stones first, the near over them
})();
// The stone of the ring at (x, u), the nearest laid last, with its tone; null between them.
function ringStoneAt(x, u) {
  let hit = null;
  for (const s of RING_STONES) {
    const dx = (x - s.x) / s.rx, du = (u - s.u) / s.ru;
    const k = dx * dx + du * du * (du < 0 ? 0.8 : 1.15) + 0.12 * fbm(x / 1.4 + s.seed, u / 1.2);
    if (k >= 1) continue;
    const top = smooth(-0.6, 0.8, du - 0.25 * dx);
    hit = { s, tone: clamp(0.1 + 0.55 * top + 0.06 * (vnoise(x / 1.1 + s.seed, u / 1.1) - 0.5), 0.03, 0.7) };
  }
  return hit;
}
// Whether a near stone of the ring lies at (x, u), before the fire.
const ringFront = (x, u) => { const st = ringStoneAt(x, u); return st !== null && st.s.front; };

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

// The ground under x the fire's bed lies on: the stone's top over the shelf, read from a table every half point over
// the fire's reach, or the floor inside the campfire's ring; null off them.
const TOPS = (() => {
  const out = [];
  for (let q = 0; q <= 240; q++) out.push(stoneTopAt(FIRE_X - 60 + q / 2));
  return out;
})();
function topUnder(x) {
  if (FIRE === "campfire") return Math.abs(x - RING.x) < RING.rx - 2 ? RING.u : null;
  const q = Math.round((x - FIRE_X + 60) * 2);
  return q < 0 || q >= TOPS.length ? null : TOPS[q];
}

// 16: the core, the fire at rest. On the shelf, an ember breathing slowly: a smooth hot heart and a halo of warm dots
// round it, never below its floor. In the ring, the campfire burnt low: embers under two charred sticks and small
// tongues licking up between them, breathing. In the lantern, its flame low and flickering gently behind the glass
// as the lantern swings, and the light it sheds lying faintly on the floor under it. Its light reaches the stone, the
// moss, the nearest stems and him through their `takes` and `lit`.
const CORE_FRAMES = 48;
function drawCore(g, S) {
  const r = PLACE.fire;
  STICK = S.stone;
  if (FIRE === "lantern") {
    // Every 2 ticks, so its swing is the question's, frame for frame.
    g.toneLoop("core", { seconds: 8, every: 2 }, (f, k) => {
      const flicker = 0.5 + 0.5 * vnoise(Math.cos(k / 96 * TAU * 4) * 1.4 + 2, Math.sin(k / 96 * TAU * 4) * 1.4);
      pool(f, S.climb, 0.32 + 0.06 * flicker);
      lantern(f, S, 2 * k, { glass: S.core, tone: 0.6 + 0.1 * flicker, flame: S.core, height: 2.6 + 0.6 * flicker });
    });
    return;
  }
  if (FIRE === "campfire") {
    g.toneLoop("core", { seconds: 8, every: 4 }, (f, k) => {
      const breath = 0.5 + 0.5 * Math.cos(k / CORE_FRAMES * TAU);
      fire(f, S.core, S.coreNear, 6 + 2 * breath, 6.5, 0.72 + 0.12 * breath, k, CORE_FRAMES, 0.8);
    });
    return;
  }
  g.toneLoop("core", { seconds: 8, every: 4 }, (f, k) => {
    const breath = 0.5 + 0.5 * Math.cos(k / CORE_FRAMES * TAU);
    eachCellIn(f, r.x - 18, r.x + 18, r.u - 6, r.u + 16, (i, j, x, u) => {
      const dx = (x - r.x) / 6, du = (u - r.u - 1.5) / 3.2;
      const d = Math.hypot(dx, du);
      if (d < 1) {
        f.tone(i, j, { surface: S.core, tone: clamp(0.6 + 0.12 * breath + 0.28 * (1 - d), 0, 1) });
        return;
      }
      // The halo in dots, its reach breathing a little.
      const halo = Math.hypot((x - r.x) / 1.3, u - r.u - 1);
      const cover = clamp(0.75 * Math.exp(-(halo - 4) / (3.5 + 2 * breath)), 0, 1);
      if (u < r.u - 2 && stoneIn(x, u) < 1) return;
      if (cover > 0.08) f.tone(i, j, { surface: S.coreNear, tone: 0.55 + 0.3 * breath, coverage: cover });
    });
  });
}

// The campfire's sticks: two charred branches crossed over the embers and a short one leaning in, round, lit on top,
// their ends glowing where they burn. Their tone and whether a cell is a glowing end, or null off them.
const STICKS = [
  { a: [RING.x - 9, RING.u - 1.2], b: [RING.x + 7, RING.u + 3.2], r: 1.25 },
  { a: [RING.x + 9.5, RING.u - 1.6], b: [RING.x - 6, RING.u + 3.6], r: 1.1 },
  { a: [RING.x - 2.5, RING.u - 2.2], b: [RING.x + 1.5, RING.u + 4.5], r: 0.85 },
];
function stickAt(x, u, turn) {
  let hit = null;
  for (const s of STICKS) {
    const dx = s.b[0] - s.a[0], du = s.b[1] - s.a[1], n = dx * dx + du * du;
    const t = clamp(((x - s.a[0]) * dx + (u - s.a[1]) * du) / n, 0, 1);
    const cx = s.a[0] + dx * t, cu = s.a[1] + du * t;
    if (Math.hypot(x - cx, u - cu) > s.r) continue;
    // Toward the middle of the ring a stick burns: embers along it, brightening and dimming on their own.
    const mid = smooth(7, 2, Math.abs(cx - RING.x));
    const ember = mid * vnoise3(x / 1.4 + Math.cos(turn), u / 1.4 + Math.sin(turn), 5);
    hit = { tone: clamp(0.04 + 0.3 * smooth(-s.r, s.r, u - cu), 0.02, 0.4), ember: ember > 0.55 ? ember : 0 };
  }
  return hit;
}

// The fire on the shelf or in the ring: tongues of uneven height rising from a bed of embers, each flickering and
// leaning at its own phase, white-yellow at the heart, orange and red only at the tips, its edge breaking into dots,
// and its halo. In the ring the near stones stand before it, the sticks lie in it, and nothing of it lies right of
// where he stands, so the fire never covers him.
const FLAME_FRAMES = 24, BEATS = 12;
const TONGUES = [{ dx: -0.75, h: 0.5, ph: 1.3 }, { dx: -0.38, h: 0.8, ph: 3.7 }, { dx: 0, h: 1, ph: 0 },
  { dx: 0.36, h: 0.72, ph: 5.1 }, { dx: 0.72, h: 0.45, ph: 2.4 }];
const CLEAR_OF_HIM = PLACE.manStands.x - 12;
function fire(f, surface, near, height, width, beat, k, frames, flare = 1) {
  const r = PLACE.fire;
  const turn = k / frames * TAU;
  const ring = FIRE === "campfire";
  // Each tongue's height and lean on this frame, looping with the frames.
  const now = TONGUES.map((tg) => ({
    dx: tg.dx * width,
    h: height * tg.h * (0.7 + 0.55 * vnoise(Math.cos(turn * 2 + tg.ph) * 1.5 + 3, Math.sin(turn * 2 + tg.ph) * 1.5)),
    lean: 9 * (vnoise(Math.cos(turn + tg.ph) + 7, Math.sin(turn + tg.ph)) - 0.5) + 2 * tg.dx,
    ph: tg.ph, base: tg.h,
  }));
  eachCellIn(f, r.x - width * 2.2 * flare - 14, r.x + width * 2.2 * flare + 14, r.u - 8, r.u + height * 1.3 + 18 * flare,
    (i, j, x, u) => {
      if (ring && (x > CLEAR_OF_HIM || u < 0.5 || ringFront(x, u))) return;
      let body = -1, along = 0;
      for (const tg of now) {
        const t = (u - r.u) / tg.h;                    // 0 at its foot, 1 at the tip
        if (t < -0.12 || t > 1.1) continue;
        // A teardrop: round at its foot, drawn out to a curling point, its waist wavering as it climbs.
        const tt = clamp(t, 0, 1);
        const waver = 1.6 * Math.sin(tt * 7 - turn * 3 + tg.ph) * tt;
        const half = width * (0.33 + 0.25 * tg.base) * Math.pow(Math.sin(Math.PI * Math.min(1, (tt + 0.18) / 1.18)), 0.7) * Math.pow(1 - tt, 0.45)
          * (1 - 0.35 * tt);
        const dx = (x - r.x - tg.dx - tg.lean * tt * tt - waver) / Math.max(0.4, half);
        // Sampled round a circle as the loop turns, so its last frame runs into its first.
        const lick = vnoise3(x / 2.2 + 1.6 * Math.cos(turn), u / 3 + 1.6 * Math.sin(turn), 2.5 + tg.ph);
        // Its foot rounds off a little into the embers, so no tongue stands on a line.
        // Its sides lick in and out, so the tongues standing together are no block.
        const b = (1 - dx * dx) - (t > 0.45 ? (t - 0.45) * 2 * (1 - lick) : 0) - (t < 0 ? -t * 9 * (0.6 + 0.8 * lick) : 0)
          - 0.6 * (1 - lick) * smooth(0.45, 1, Math.abs(dx));
        if (b > body) { body = b; along = t; }
      }
      // The sticks lie in the fire, over its bed, under its hot heart.
      if (ring && body < 0.55) {
        const st = stickAt(x, u, turn);
        if (st) {
          f.tone(i, j, st.ember ? { surface, tone: clamp(beat * (0.3 + 0.6 * st.ember), 0, 1) } : { surface: STICK, tone: st.tone });
          return;
        }
      }
      // The bed of embers: a lumpy heap, higher in the middle, its top uneven and its foot sinking into the ground,
      // glowing in spots that brighten and dim on their own. It lies on the ground under it, and nowhere past it.
      const across = (x - r.x) / (width * (ring ? 1.15 : 1.6));
      const ground = topUnder(x);
      const heap = ground === null ? 0 : 1 - across * across;
      const top = ground + 0.5 + heap * (ring ? 0.8 + 1.6 * vnoise(x / 2.6 + 11, 3.1) : 2 + 4 * vnoise(x / 2.6 + 11, 3.1));
      const foot = ground - 1.5 - heap * (1.5 + 2 * vnoise(x / 3.3 + 4, 7.7));
      if (heap > 0 && u <= top && u >= foot && (u < ground + 0.5 + 2.5 * vnoise(x / 1.8, 5.5) || body < 0.55)) {
        const glow = vnoise3(x / 1.7 + Math.cos(turn), u / 1.7 + Math.sin(turn), 2);
        const into = Math.min(top - u, u - foot) / 1.5;
        const cover = smooth(0, 1, into) * smooth(0, 0.35, heap) * smooth(foot - 0.5, foot + 2.5, u + 2 * glow);
        if (cover > 0.08) {
          const tone = clamp(beat * (0.25 + 0.6 * glow * heap), 0, 1);
          f.tone(i, j, cover >= 0.98 ? { surface, tone } : { surface, tone, coverage: cover });
          return;
        }
      }
      if (body > 0) {
        // Hottest low in the middle, cooler toward the edges and the tips; the edge sinks into dots, never dark.
        const tone = clamp(beat * (0.04 + 0.96 * Math.pow(body, 0.9) * (1 - 0.6 * along)), 0, 1);
        const cover = smooth(0, 0.45, body);
        if (cover >= 0.98) f.tone(i, j, { surface, tone });
        else if (cover > 0.08) f.tone(i, j, { surface, tone, coverage: cover });
        return;
      }
      // The fire's halo, warm dots thinning outward, and quickly downward over the stone or the floor.
      const d = Math.hypot((x - r.x) / 1.3, (u - r.u - height * 0.3) / 1.7);
      const low = Math.exp(-Math.max(0, r.u - u) / 3);
      const cover = clamp(0.62 * beat * Math.exp(-d / (7 * flare)) * low, 0, 1);
      if (cover > 0.13) f.tone(i, j, { surface: near, tone: 0.4 + 0.5 * beat, coverage: cover });
    });
}
// The sticks' own surface, set by drawCore and drawFlame: the stone's grey, charred wood taking a little warm light.
let STICK = null;

// The lantern, a hurricane lantern hanging from its hook by its wire bail, swinging a few degrees as a pendulum at
// `tick`: from the hook down, the bail's arch to its pivots on the two side tubes, the vented top and its chimney, the
// pear-shaped glass globe with two guard wires before it and the flame inside on its wick, and the fount at its foot.
// The frame is dark metal, its edges catching the glass's light; the glass is lit from within, brightest round the
// flame. `look`: {glass, tone, flame, height, halo, haloCover, beat}.
function lantern(f, S, tick, look) {
  // At a point a tone cell, a few degrees' swing is under a point at the glass: the lantern is not turned, which would
  // break its small shapes into other cells every frame, but carried whole a point to each side at the swing's ends,
  // its bail leaning from the hook to it.
  const shift = Math.round(LANTERN.reach * Math.sin(LANTERN.sway * Math.sin(tick / LANTERN.period * TAU)));
  const beat = look.beat === undefined ? 1 : look.beat;
  // The frame in the stone's grey, which takes a little of the light as tin and iron do; where it faces the glass (the
  // top's underside, the tubes' inner edges, the fount's shoulder) it catches the glass's warm light.
  const frame = S.stone, shine = S.climb;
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
    // The glass's halo, warm dots round it under the question.
    if (look.halo) {
      const d = Math.hypot(X, (Y - 11.5) * 0.75);
      const cover = clamp(look.haloCover * beat * Math.exp(-(d - 4) / 3.5), 0, 0.8);
      if (d > 3.5 && cover > 0.13) f.tone(i, j, { surface: look.halo, tone: 0.4 + 0.5 * beat, coverage: cover });
    }
  });
}
// The lantern's light on the floor under it: warm dots on the moss in a wide soft pool, never over the row he stands
// on, so it lies round his feet and not on him.
function pool(f, surface, strength) {
  const cx = LANTERN.x - 2;
  eachCellIn(f, cx - 40, cx + 40, 0, PLACE.manStands.u - 0.5, (i, j, x, u) => {
    if (stoneIn(x, u) < 1) return;
    const spread = Math.exp(-Math.pow((x - cx) / 26, 2)) * smooth(0, 4, u) * smooth(PLACE.manStands.u, 7, u);
    const cover = clamp(strength * spread * (0.75 + 0.5 * vnoise(x / 3, u / 1.5)), 0, 0.55);
    if (cover > 0.06) f.tone(i, j, { surface, tone: clamp(0.25 + 0.6 * cover, 0, 1), coverage: cover });
  });
}

// The fire's light climbing the stems: on the face of each stem turned to the fire, warm dots, dense near the fire and
// on the nearest stems, thinning with the distance along the stem (from the shelf or the ring, upward; from the
// lantern, up and down) and with each stem's distance to a few dots and to none, never a hard top.
function climbStems(f, surface, strength, reach) {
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
      if (toward < -0.3) return;
      const high = FIRE === "lantern" ? Math.abs(u - r.u) : Math.max(0, u - r.u);
      const fall = Math.exp(-high / (reach * 0.35)) * smooth(reach, reach * 0.4, high);
      const cover = clamp(strength * near * fall * smooth(-0.3, 0.7, toward), 0, 0.6);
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
// The urgency's sparks, rising from `from` {x, u}, `spread` times as wide as from the fire, `rise` times as high.
function sparks(f, S, k, from, spread, rise) {
  for (const sp of SPARKS) {
    const t = (k / BEATS + sp.phase) % 1;
    const x = from.x + spread * (sp.x + sp.lean * t * t), u = from.u + rise * sp.rise * t;
    if (FIRE === "campfire" && x > CLEAR_OF_HIM) continue;
    const i = Math.floor(x / f.cell.width), j = Math.floor((HEIGHT - u) / f.cell.height);
    if (i < 0 || j < 0 || i >= f.columns || j >= f.rows) continue;
    f.tone(i, j, { surface: S.spark, tone: clamp(1 - t, 0.25, 1) });
  }
}

// 19: the flame, one at a time. While the agent asks, the fire flames and its light climbs the nearest stems: on the
// shelf and in the ring, a fire of five tongues; in the lantern, its flame rises and brightens behind the glass, the
// glass blazes and warm dots ring it, and its light lies brighter on the floor under it. When the question is urgent
// it is the same fire taller and redder, beating once a second and never below a floor, sparks rising from it (from
// the lantern's chimney).
function drawFlame(g, S) {
  const r = PLACE.fire;
  STICK = S.stone;
  if (FIRE === "lantern") {
    // Both loops are the lantern's swing long, so it swings on unbroken from the calm into the question and the urgency.
    g.toneLoop("flame-urgent", { seconds: 2, every: 2 }, (f, k) => {
      const beat = 0.75 + 0.25 * (0.5 + 0.5 * Math.cos(k / BEATS * TAU));
      climbStems(f, S.climb, 1.9 * beat, 230);
      pool(f, S.climb, 0.95 * beat);
      lantern(f, S, 2 * k, { glass: S.urgent, tone: 0.95, flame: S.urgent, height: 5.2 * beat, halo: S.spark,
        haloCover: 0.95, beat });
      sparks(f, S, k, { x: LANTERN.x, u: LANTERN.u - 4 }, 0.5, 0.8);
    }).either("flame").when("urgent");
    g.toneLoop("flame-asking", { seconds: 2, every: 2 }, (f, k) => {
      const flicker = 0.92 + 0.08 * vnoise(Math.cos(k / FLAME_FRAMES * TAU) * 2 + 5, Math.sin(k / FLAME_FRAMES * TAU) * 2);
      climbStems(f, S.climb, 0.9 * flicker, 170);
      pool(f, S.climb, 0.7 * flicker);
      lantern(f, S, 2 * k, { glass: S.flame, tone: 0.9 * flicker, flame: S.flame, height: 4.6 * flicker,
        halo: S.flameNear, haloCover: 0.7 });
    }).either("flame").when("asking");
    return;
  }
  const ring = FIRE === "campfire";
  g.toneLoop("flame-urgent", { seconds: 1, every: 2 }, (f, k) => {
    const beat = 0.75 + 0.25 * (0.5 + 0.5 * Math.cos(k / BEATS * TAU));
    climbStems(f, S.climb, 1.9 * beat, 230);
    fire(f, S.urgent, S.spark, (ring ? 44 : 58) * beat, ring ? 13 : 15, beat, k, BEATS, ring ? 1.15 : 1.3);
    sparks(f, S, k, { x: r.x, u: r.u + (ring ? 28 : 36) }, 1, 1);
  }).either("flame").when("urgent");
  g.toneLoop("flame-asking", { seconds: 2, every: 2 }, (f, k) => {
    const flicker = 0.92 + 0.08 * vnoise(Math.cos(k / FLAME_FRAMES * TAU) * 2 + 5, Math.sin(k / FLAME_FRAMES * TAU) * 2);
    climbStems(f, S.climb, 0.9 * flicker, 170);
    fire(f, S.flame, S.flameNear, ring ? 30 : 38, ring ? 11 : 12, 1, k, FLAME_FRAMES);
  }).either("flame").when("asking");
}
