// The wood: the air and its mist, the crowns high up, the far stems in the mist, the stems, the near stem he comes in
// behind, the floor, the mossy stone, the sunbeams by day, the core at the crystal's root and the question's flame; and
// the places the other sources stand on.
//
// Things come out of the dark through dots: the air is a weave of two inks far apart; the far stems and the crowns are
// stills in steps of 2 whose edges sink by the share of their block they cover; the stems are smooth near the core and
// sink into dots upward and inward, toward the text; the stone is smooth on top, where the core warms it, and sinks
// into moss and dark. No moonlight is drawn into a still: the moon's light is a lift of its own (Task 7), so a new moon
// leaves the core alone to light the wood.

// ---- the stone -----------------------------------------------------------------------------------------------------
// A rounded granite boulder low in the strip, its foot in the floor, its crown a little flattened.
const STONE = { x: 126, foot: 14, rx: 58, h: 60, lean: -0.12, seed: 4 };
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
const ROOT_X = 122;
const PLACE = {
  root: { x: ROOT_X, u: stoneTopAt(ROOT_X) },
  stoneTop: (x) => stoneTopAt(x),
  stoneBox: { x0: STONE.x - STONE.rx - 2, x1: STONE.x + STONE.rx + 2, u0: STONE.foot - 10, u1: STONE.foot + STONE.h + 4 },
  // The gap in the crowns, facing the moon's highest stand; everything bright in it lies in the strip's right 150 pt
  // (C4). Task 7 cuts it.
  gap: { x0: 150, x1: 236, u0: 548, u1: 646 },
  // He comes in from the window's right edge behind the near stem and stands right of the stone (his feet).
  manEnters: { x: 262, u: 10 },
  manStands: { x: 206, u: 12 },
};
// Where a grown form can reach: up from the root, leaning outward to each side.
PLACE.crystalBox = { x0: ROOT_X - 46, x1: ROOT_X + 46, u0: PLACE.root.u - 2, u1: PLACE.root.u + 118 };

// ---- the stems -----------------------------------------------------------------------------------------------------
// The stems between the far wood and the stone: middle x at the foot, width, foot, lean (pt across over the height).
const STEMS = [
  { x: 42, w: 14, foot: 36, lean: 3, seed: 1 },
  { x: 86, w: 20, foot: 26, lean: -4, seed: 2 },
  { x: 176, w: 10, foot: 52, lean: 2, seed: 3 },
  { x: 210, w: 16, foot: 38, lean: -2, seed: 5 },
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
  // Under the floor's line the roots sink into it.
  return { across, half, rise };
}
// The bark's tone across a stem: a round trunk lit softly from above, darker at both edges, with furrows of bark.
function barkTone(s, x, u, a) {
  const round = Math.sqrt(Math.max(0, 1 - a * a));
  const furrow = vnoise(x / 1.6 + s.seed * 7, u / 16);
  const plate = vnoise(x / 3 + s.seed, u / 5);
  let tone = 0.08 + 0.22 * round * (0.75 + 0.25 * a) + 0.08 * (plate - 0.5);
  if (furrow < 0.32) tone *= 0.45;
  return clamp(tone, 0.02, 0.4);
}
// A stem's coverage: whole near the core, sinking into dots upward and inward, toward the text.
function stemCover(x, u) {
  const up = smooth(150, 600, u), inward = smooth(110, 0, x);
  return clamp(1 - 0.62 * up - 0.4 * inward, 0.18, 1);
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
// The crowns close high up: a ragged lower edge of drooping boughs, thinner toward the text.
function canopyLow(x) {
  return 470 + 26 * fbm(x / 46, 4.4) + 18 * smooth(120, 0, x)
    - 14 * Math.pow(Math.abs(Math.sin(x / 13 + 1.7 * fbm(x / 30, 1.1))), 3);
}
// A block's share under the crowns, from its 4 × 4 samples.
function canopyIn(x, u, w, h) {
  let n = 0, inside = 0;
  for (let sy = 0; sy < 4; sy++) for (let sx = 0; sx < 4; sx++) {
    const px = x + (sx - 1.5) / 4 * w, pu = u + (sy - 1.5) / 4 * h;
    n++;
    // Boughs hang below the edge in tiers, ragged.
    const hang = 12 * smooth(0.45, 0.8, vnoise(px / 7, pu / 4 + 3));
    if (pu >= canopyLow(px) - hang) inside++;
  }
  return inside / n;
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
  if (stoneIn(x, u) < 0.92 && u > STONE.foot + 1) return true;
  if (stemAt(NEAR, x, u) && Math.abs(stemAt(NEAR, x, u).across) < 0.9) return true;
  for (const s of STEMS) {
    const at = stemAt(s, x, u);
    if (at && Math.abs(at.across) < 0.9 && stemCover(x, u) >= 0.98 && u > s.foot + 2) return true;
  }
  return false;
}

// ---- the drawers ---------------------------------------------------------------------------------------------------
// The air's tones from the canvas's top down, [u, tone]: under the crowns, a mist band low between the far stems' feet,
// dark again at the floor. The field under everything is the air's dark ink alone, so the ground under the text is dark
// at every hour and the field's edge past the canvas never shows; the mist itself is laid over the canvas in the
// crowns' still, fading toward the text.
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

// 8: the crowns and the air under them, a still in steps of 2 over the canvas: the air's mist, fading toward the text
// to the field's dark, and high up the crowns closing, their ragged edge standing in the mist as dots by the share of
// its block they cover.
function drawCanopy(g, S) {
  g.toneStill("canopy", { step: 2 }, (f) => {
    eachCell(f, (i, j, x, u) => {
      const air = airTone(u) * mix(UNDER, 1, smooth(-6, 90, x));
      const share = u < 430 ? 0 : canopyIn(x, u, f.cell.width, f.cell.height) * (1 - 0.35 * smooth(80, 0, x));
      if (share <= h2(x * 0.71, u * 1.37)) { f.tone(i, j, { surface: S.air, tone: air }); return; }
      // Tiers of boughs: needles paler along each bough's top, dark under it.
      const tier = vnoise(x / 9 + 2, u / 3.2), fine = vnoise(x / 2.2, u / 1.8);
      const tone = 0.04 + 0.4 * smooth(0.45, 0.85, tier) * (0.55 + 0.45 * fine) * (1 - 0.4 * smooth(560, 660, u));
      f.tone(i, j, { surface: S.canopy, tone });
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
      lay(f, i, j, S.far, tone, share * (1 - 0.75 * smooth(200, 500, u)) * smooth(68, 84, u) * (0.3 + 0.7 * smooth(-6, 90, x)));
    });
  });
}

// 10: the stems and the floor, a still in single points.
function drawStems(g, S) {
  g.toneStill("stems", {}, (f) => {
    eachCell(f, (i, j, x, u) => {
      // The stems, the nearer over the farther (the list runs far to near by foot).
      let laid = false;
      for (const s of STEMS.slice().sort((a, b) => b.foot - a.foot)) {
        const at = stemAt(s, x, u);
        if (!at) continue;
        let tone = barkTone(s, x, u, at.across);
        // A dark point along each edge, so the trunk stands off the air.
        if (Math.abs(at.across) > 1 - 1.2 / at.half) tone = 0.02;
        const root = smooth(s.foot - 3, s.foot + 4, u);
        lay(f, i, j, S.bark, tone, stemCover(x, u) * root);
        laid = root > 0.5;
      }
      if (laid || u > 120) return;
      const cover = floorCover(x, u);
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
// bare top round the root, where the core warms it.
function mossOn(x, u) {
  const d = Math.hypot((x - ROOT_X) / 1.4, u - PLACE.root.u);
  const bare = smooth(10, 26, d);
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
      if (u > 500 || u < 12 || x < 30) return;
      // Across the beams and along them.
      const across = x * -BEAM[1] + u * BEAM[0], along = -(x * BEAM[0] + u * BEAM[1]);
      const band = vnoise(across / 16 + 4, 1.5);
      const shimmer = vnoise3(across / 7, along / 90 + Math.cos(turn) * 0.4, Math.sin(turn) * 0.4);
      const strength = smooth(0.65, 0.84, band) * (0.45 + 0.55 * shimmer);
      const fall = smooth(520, 400, u) * (0.55 + 0.45 * smooth(0, 140, u)) * smooth(10, 70, x);
      const tone = 0.6 * strength * fall;
      if (tone > 0.07) f.tone(i, j, { tone });
    });
  }).when("day").follows({ what: "lift", of: "cover", line: [[0, 1], [1, 0.12]], inertia: 2 });
}

// 16: the core, an ember at the crystal's root breathing slowly: a smooth hot heart and a halo of warm dots round it,
// never below its floor. Its light reaches the stone, the moss and the nearest stems through their `takes` and `lit`.
const CORE_FRAMES = 48;
function drawCore(g, S) {
  const r = PLACE.root;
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

// 19: the flame, one at a time. While the agent asks, the core flames: a tongue of fire rising from the root, hottest
// at its heart and flickering, its light reaching far up the stems. When the question is urgent the flame burns red,
// taller, and beats once a second, never below a floor, red sparks rising from it.
const FLAME_FRAMES = 24, BEATS = 12;
function flameTongue(f, surface, near, height, width, beat, heat, k, frames, flare = 1) {
  const r = PLACE.root;
  const turn = k / frames * TAU;
  // Three tongues from one bed of embers, the middle one tallest, each licking at its own phase.
  const tongues = [{ dx: 0, h: 1, w: 1, ph: 0 }, { dx: -0.55, h: 0.62, w: 0.6, ph: 2.1 }, { dx: 0.5, h: 0.72, w: 0.62, ph: 4.2 }];
  eachCellIn(f, r.x - width * 2 * flare - 14, r.x + width * 2 * flare + 14, r.u - 3, r.u + height + 18 * flare, (i, j, x, u) => {
    let body = -1, along = 0;
    for (const tg of tongues) {
      const hh = height * tg.h * (0.85 + 0.3 * vnoise(Math.cos(turn + tg.ph) + 3, Math.sin(turn + tg.ph)));
      const t = (u - r.u) / hh;                        // 0 at the root, 1 at the tip
      if (t < 0 || t > 1.05) continue;
      const sway = 4 * (vnoise3(t * 2 + tg.ph, Math.cos(turn), Math.sin(turn)) - 0.5) * t;
      const half = width * tg.w * (1 - Math.pow(clamp(t, 0, 1), 0.75)) * (0.8 + 0.35 * Math.sqrt(clamp(t * 4, 0, 1)));
      const dx = (x - r.x - tg.dx * width - sway) / Math.max(0.5, half);
      const lick = vnoise3(x / 2.5, u / 3.5 - k / frames * 8, 2.5 + tg.ph);
      const b = (1 - dx * dx) - (t > 0.55 ? (t - 0.55) * 2.2 * (1 - lick) : 0);
      if (b > body) { body = b; along = t; }
    }
    if (body > 0) {
      // Hottest low in the middle, darker toward the edges and the tips.
      const tone = clamp(beat * heat * (0.4 + 0.65 * Math.sqrt(body) * (1 - 0.55 * along)), 0, 1);
      f.tone(i, j, { surface, tone });
      return;
    }
    // The flame's halo, warm dots thinning outward.
    if (u < r.u - 1) return;
    const d = Math.hypot((x - r.x) / 1.3, (u - r.u - height * 0.3) / 1.7);
    const cover = clamp(0.62 * beat * Math.exp(-d / (7 * flare)), 0, 1);
    if (cover > 0.1) f.tone(i, j, { surface: near, tone: 0.4 + 0.5 * beat, coverage: cover });
  });
}
// The flame's light climbing the stems: on the side of each stem that faces the root, warm dots from its foot up,
// dense low and near, thinning with the height and the distance, so the light reaches far up the nearest trunks.
function climbStems(f, surface, strength, reach, spread = 70) {
  const r = PLACE.root;
  for (const s of STEMS) {
    const away = Math.abs(s.x - r.x);
    if (away > 110) continue;
    const near = Math.exp(-away / spread);
    eachCellIn(f, s.x - s.w * 1.4, s.x + s.w * 1.4, s.foot, s.foot + reach, (i, j, x, u) => {
      const at = stemAt(s, x, u);
      if (!at) return;
      // The face turned to the root: across −1…1 toward it.
      const toward = at.across * Math.sign(r.x - s.x);
      if (toward < -0.2) return;
      const high = Math.max(0, u - r.u);
      const fall = Math.exp(-high / (reach * 0.42));
      const cover = clamp(strength * near * fall * (0.3 + 0.7 * smooth(-0.2, 0.8, toward)), 0, 0.85);
      if (cover < 0.1) return;
      f.tone(i, j, { surface, tone: clamp(0.35 + 0.5 * cover, 0, 1), coverage: cover });
    });
  }
}
const SPARKS = (() => {
  const r = mulberry(31), out = [];
  for (let n = 0; n < 26; n++) out.push({ x: (r() - 0.5) * 12, phase: r(), lean: (r() - 0.5) * 22, rise: 40 + 40 * r() });
  return out;
})();
function drawFlame(g, S) {
  const r = PLACE.root;
  g.toneLoop("flame-urgent", { seconds: 1, every: 2 }, (f, k) => {
    const beat = 0.7 + 0.3 * (0.5 + 0.5 * Math.cos(k / BEATS * TAU));
    climbStems(f, S.climbRed, 2.2 * beat, 190, 100);
    flameTongue(f, S.urgent, S.spark, 50 * beat + 6, 12 * (0.8 + 0.2 * beat), beat, 0.9, k, BEATS, 1.3);
    for (const sp of SPARKS) {
      const t = (k / BEATS + sp.phase) % 1;
      const x = r.x + sp.x + sp.lean * t * t, u = r.u + 30 + sp.rise * t;
      const i = Math.floor(x / f.cell.width), j = Math.floor((HEIGHT - u) / f.cell.height);
      if (i < 0 || j < 0 || i >= f.columns || j >= f.rows) continue;
      f.tone(i, j, { surface: S.spark, tone: clamp(1 - t, 0.25, 1) });
    }
  }).either("flame").when("urgent");
  g.toneLoop("flame-asking", { seconds: 2, every: 2 }, (f, k) => {
    const flicker = 0.92 + 0.08 * vnoise(Math.cos(k / FLAME_FRAMES * TAU) * 2 + 5, Math.sin(k / FLAME_FRAMES * TAU) * 2);
    climbStems(f, S.climb, 0.75 * flicker, 170);
    flameTongue(f, S.flame, S.flameNear, 40, 10, 1, 1, k, FLAME_FRAMES);
  }).either("flame").when("asking");
}
