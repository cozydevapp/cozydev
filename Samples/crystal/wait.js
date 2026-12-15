// The wait: while a question has stood unanswered a while, hoar frost creeps over the stone from its foot up, and thaws
// in seconds once it is answered (C11). Hoar frost grows on a clear still night where a surface loses its warmth to the
// open sky: first at the ground, where the cold air pools, on what is thin and holds little warmth (the tips of the
// moss) before what holds much (the stone's body), and on edges turned up to the sky; it grows as needles and little
// stars of ice, not as a film, and never where something warm is near. So it comes as needles on the tops of the moss
// at the stone's foot and on a narrow rim of the floor round it, and climbs the tops of the stone's cushions, the lips of
// its rough grain and its contour, leaving most of the rock dark between them; it stops in a ragged line a little under
// the dome's top, where the cold air ends, short of the crystal and its warm heart; and none lies before the lantern's
// light on the floor. Where they face the lantern the needles are warmed toward its amber.
//
// Twelve parts, one a stage, each adding its own needles and leaving the earlier ones as they lie, so the first so many
// showing (a `count` of `waited`) is the frost at that stage and it creeps by new needles. A needle is two or three full
// cells of the frost laid on full cells of the stills (`fullAt`): a frost cell over a sinking one would replace it. Now
// and then one dot of a needle glints white for a tick or two (`frost-glint`, a group of loops by the stage reached).

const FROST_PARTS = 12;
// The frost's stages by the minutes waited, and how soon it follows: it begins after five minutes and is whole at 45;
// at the answer it thaws back in a few seconds.
const FROST_LINE = [[0, 0], [5, 0], [10, 3], [20, 7], [45, 12]], FROST_INERTIA = 6;
// Where the cold air ends: this share of the dome's height over its foot, ragged by a few points.
const FROST_TOP = 0.52;
// How far the frost reaches over the floor beyond the stone's foot, in points at most.
const FROST_RIM = 8;
// The share of the candidate edges a needle grows on, so most of the stone stays dark between them: few on the side
// turned from the gap, most on the side the gap's moonlight falls on, where the stone loses its warmth to the open sky.
const FROST_SEED = [0.05, 0.32];
const frostSeed = (x) => mix(FROST_SEED[0], FROST_SEED[1], smooth(STONE.x - 30, STONE.x + 35, x));
// How much of a cell a needle's cells cover from its foot to its tip, a whole one at its foot, tapering.
const FROST_TAPER = [1, 0.95, 0.85, 0.7, 0.6];
// One needle's dot in this many glints, once in each round of its loop.
const FROST_GLINT_ONE_IN = 40, FROST_GLINT_SECONDS = 5, FROST_GLINT_EVERY = 2;

// The needles' shapes, as cells from their foot (x right, u up), long enough to read as needles in a window and not as
// a speckle: upright ones of three and four points, two leaning ones, a little fan of three blades, a feather of two,
// and a short one lying along a lip.
const NEEDLES = [[[0, 0], [0, 1], [0, 2], [0, 3]], [[0, 0], [0, 1], [0, 2]], [[0, 0], [0, 1], [-1, 2], [-1, 3]],
  [[0, 0], [0, 1], [1, 2], [1, 3]], [[0, 0], [0, 1], [0, 2], [-1, 2], [1, 2], [0, 3]], [[0, 0], [-1, 1], [1, 1], [0, 1], [0, 2]],
  [[0, 0], [1, 0], [2, 1]]];

// The dome's top and where the frost stops on it at x.
const FROST_LINE_U = (x) => STONE.foot + FROST_TOP * STONE.h + 3 * fbm(x / 9 + 3, 4.1) + 1.5 * fbm(x / 3, 1.7);

// How near the floor at (x, u) lies to the stone, in points, up to `FROST_RIM` (beyond it, null).
function floorFromStone(x, u) {
  for (let r = 0.5; r <= FROST_RIM; r += 0.5) {
    for (let k = 0; k < 16; k++) {
      const a = k / 16 * TAU;
      if (stoneIn(x + r * Math.cos(a), u + r * Math.sin(a)) < 1) return r;
    }
  }
  return null;
}

// Whether (x, u), a full cell of the stills `bed`, is an edge turned up to the sky where a needle may grow, and when it
// comes there, 0…1 of the stages (over 1: never).
function frostEdge(x, u, bed) {
  const tuft = vnoise(x / 1.3, u / 1.1);
  const noise = 0.1 * fbm(x / 8 + 2, u / 6) + 0.08 * (h2(x * 1.71, u * 2.37) - 0.5);
  if (bed.what === "floor") {
    // The floor's moss, its tufts' tops, on a rim round the stone's foot, first at the foot, the rim's edge ragged; never
    // before the lantern's light on the floor.
    if (x > POOL.left - 4 || tuft < 0.5) return null;
    const out = floorFromStone(x, u);
    if (out === null || out > FROST_RIM * (0.7 + 0.3 * vnoise(x / 4, 2.3))) return null;
    return 0.02 + 0.22 * out / FROST_RIM + noise;
  }
  if (bed.what !== "moss" && bed.what !== "stone") return null;    // bark: no frost (the near stem, the lit stems)
  // Up the dome from its foot to the frost's line, the moss sooner than the rock.
  const top = FROST_LINE_U(x);
  if (u > top) return null;
  const rise = clamp((u - STONE.foot) / (top - STONE.foot), 0, 1);
  if (bed.what === "moss") {
    // The tops of the cushions and the tips standing up from them.
    const crest = mossOn(x, u) - mossOn(x, u + 1.5);
    if (crest < 0.03 && tuft < 0.72) return null;
    return 0.08 + 0.8 * rise + noise - 0.04;
  }
  // The rock: its contour where it turns up (the lip a point under the outline) and the lips of its rough grain.
  const lip = stoneIn(x, u + 1.5) >= 1;
  const grain = fbm(x / 4 + 9, u / 3) - fbm(x / 4 + 9, u / 3 + 0.8);
  if (!lip && !(grain > 0.12 && stoneUp(x, u) > 0.35)) return null;
  return 0.16 + 0.8 * rise + noise;
}
// How far the stone's face at (x, u) turns up to the sky, 0…1, as its tone is lit (`stoneTone`).
function stoneUp(x, u) {
  const b = STONE;
  const dx = (x - b.x) / b.rx, du = Math.max(0, (u - b.foot) / b.h);
  const nz = Math.sqrt(Math.max(0, 1 - Math.min(1, dx * dx * 0.8 + du * du * 0.9)));
  const n = norm([dx * 1.1, 0.3 + du * 1.4, nz * 0.8]);
  return Math.max(0, n[1]);
}
// How far a needle at x faces the lantern, 0…1: the stone's flank toward it and the floor under it, warmed.
const frostWarmth = (x) => smooth(PLACE.fire.x - 70, PLACE.fire.x - 20, x);

// The needles in the order they grow, each {cells: [[i, j]], stage 1…12, warm}, worked out once on the lattice of `f`
// (every frost layer has the same).
let FROST_NEEDLES = null;
function frostNeedles(f) {
  if (FROST_NEEDLES) return FROST_NEEDLES;
  const w = f.cell.width, h = f.cell.height, taken = new Set(), out = [];
  const box = PLACE.stoneBox;
  eachCellIn(f, box.x0 - FROST_RIM, box.x1, 0, box.u1, (i, j, x, u) => {
    if (h2(x * 0.731 + 5, u * 1.913) > frostSeed(x)) return;
    const bed = fullAt(x, u);
    if (!bed) return;
    const when = frostEdge(x, u, bed);
    if (when === null || when > 1) return;
    const shape = NEEDLES[Math.floor(h2(x * 2.31, u * 0.57) * NEEDLES.length)];
    const cells = [];
    for (const [di, du] of shape) {
      const ci = i + di, cj = j - du, cx = x + di * w, cu = u + du * h;
      const key = ci * 4096 + cj;
      // Each of its cells on a full cell of the stills, free, and under the frost's line.
      if (taken.has(key) || !fullAt(cx, cu) || (fullAt(cx, cu).what !== "floor" && cu > FROST_LINE_U(cx))) return;
      cells.push([ci, cj]);
    }
    for (const [ci, cj] of cells) taken.add(ci * 4096 + cj);
    out.push({ cells, stage: clamp(Math.ceil(clamp(when, 0, 1) * FROST_PARTS), 1, FROST_PARTS), warm: frostWarmth(x),
      x, u });
  });
  FROST_NEEDLES = out;
  return out;
}
// A needle's tone: the frost's cold white, warmed toward the lantern's side (S.frost: 0 warm, 0.5 white, 1 a glint).
const frostTone = (n) => 0.5 - 0.3 * n.warm;

// 18: the frost, in parts, after the stone it lies on and before the spirits, who walk over it, and the lantern's light.
function drawFrost(g, S) {
  g.toneParts("frost", FROST_PARTS, {}, (f, k) => {
    for (const n of frostNeedles(f)) {
      if (n.stage !== k + 1) continue;
      // Its foot a full dot of ice, its blades thinning to their tips, sinking into what they lie on.
      n.cells.forEach(([i, j], c) => f.tone(i, j, { surface: S.frost, tone: frostTone(n),
        coverage: FROST_TAPER[Math.min(c, FROST_TAPER.length - 1)] }));
    }
  }).follows({ what: "count", of: "waited", line: FROST_LINE, inertia: FROST_INERTIA });
}

// The minutes waited at which the count of parts shown rounds up to `stage` (the line read backward), a little after.
function frostWaitedFor(stage) {
  const v = stage - 0.5 + 0.2;
  for (let k = 1; k < FROST_LINE.length; k++) {
    const [a, va] = FROST_LINE[k - 1], [b, vb] = FROST_LINE[k];
    if (v <= vb && vb > va) return a + (b - a) * (v - va) / (vb - va);
  }
  return FROST_LINE[FROST_LINE.length - 1][0];
}

// The frost's glints: now and then one dot of a needle flashes white for a frame or two, each at its own moment of the
// loop, one dot in `FROST_GLINT_ONE_IN`. A loop cannot know how many parts show, so the loops are a group, one for
// each stage, each shown over the minutes waited at which that stage is reached, glinting only on the needles laid by
// then (after the frost, before the spirits).
function drawFrostGlints(g, S) {
  const frames = FROST_GLINT_SECONDS * 24 / FROST_GLINT_EVERY;
  for (let stage = FROST_PARTS; stage >= 1; stage--) {
    const from = frostWaitedFor(stage), to = stage === FROST_PARTS ? 240 : frostWaitedFor(stage + 1);
    g.toneLoop("frost-glint-" + stage, { seconds: FROST_GLINT_SECONDS, every: FROST_GLINT_EVERY }, (f, k) => {
      for (const n of frostNeedles(f)) {
        if (n.stage > stage) continue;
        n.cells.forEach(([i, j], c) => {
          const pick = h2(i * 0.917 + c, j * 1.37);
          if (pick * FROST_GLINT_ONE_IN >= 1) return;
          // Its moment in the loop, and one frame or two.
          const at = Math.floor(h2(j * 0.613, i * 2.11 + c) * frames), long = h2(i, j * 3.3) < 0.5 ? 1 : 2;
          if ((k - at + frames) % frames < long) f.tone(i, j, { surface: S.frost, tone: 1 });
        });
      }
    }).either("frost-glint").when("in:waited:" + from.toFixed(2) + ":" + to.toFixed(2));
  }
}
