// The wait: while a question has stood unanswered a while, hoar frost creeps over the wood's floor and the stone from
// the stone's foot up, and thaws in seconds once it is answered (C11). Hoar frost grows on a clear still night where a
// surface loses its warmth to the open sky: first at the ground, where the cold air pools, and on what is thin and holds
// little warmth (the tips of the moss) before what holds much (the stone's body); on faces turned up to the sky before
// flanks; never where something warm is near (the lantern's light on the floor, the crystal's warm heart). So it comes
// as pale dots on the moss at the stone's foot and on the floor before it, thickens there and climbs the tops of the
// stone's cushions, then its upturned faces, sparse on bare rock, and the feet of the stems away from the lantern; it
// stops where the cold air ends, a ragged line a little over the stone's crown, with a clear ring round the crystal's
// root, and never under the stone's sheltered belly.
//
// Twelve parts, each the whole frost at one stage, laid over the last (a part draws every cell its stage reaches, and
// thicker where it has stood longer), so the first so many showing (a `count` of `waited`) is the frost at that stage.
// Each cell is a sinking cell of the frost's pale ink over a full cell of the stills (`fullAt`): a frost cell over a
// sinking one would replace it.

const FROST_PARTS = 12;
// The frost's stages by the minutes waited, and how soon it follows: it begins after five minutes and is whole at 45;
// at the answer it thaws back over about twenty seconds.
const FROST_LINE = [[0, 0], [5, 0], [10, 3], [20, 7], [45, 12]], FROST_INERTIA = 6;
// Where the cold air ends, in points over the floor: the frost's highest reach, ragged.
const FROST_TOP = 96;
// The lantern's pool on the floor (wood.js, `pool`) keeps the floor clear right of this, give or take its ragged edge:
// the pool reaches as far left as x 143 at the urgency's beat, and a frost cell under one of its dots would come and go.
const FROST_WARM_X = 134;
// The clear ring round the crystal's root, in points (its x squeezed as the moss's bare patch is).
const FROST_HEART = 9;

// When the frost reaches (x, u), 0…1 of its stages (over 1: never), and how thick it lies there at most: on a cell of
// `bed` (`fullAt`), from the floor up, the moss's tips first, the stone's upturned faces before its flanks, bark last
// and thinnest; on the floor only in front of the stone's foot, thinning out away from it and before the lantern's
// light; never round the crystal's root.
function frostAt(x, u, bed) {
  const height = smooth(2, FROST_TOP, u + 10 * fbm(x / 17 + 4, 1.3));
  let when = 0.04 + 0.8 * height + 0.12 * fbm(x / 8 + 2, u / 6) + 0.08 * (h2(x * 1.71, u * 2.37) - 0.5);
  let thick = 1;
  const tuft = vnoise(x / 1.3, u / 1.1);
  if (bed.what === "moss" || bed.what === "floor") {
    // The moss's tips first and thickest, the tops of its cushions most; between the tufts, little.
    when -= 0.06 + 0.12 * (tuft - 0.5);
    thick = 0.25 + 0.6 * smooth(0.4, 0.75, tuft);
    if (bed.what === "moss") thick += 0.5 * smooth(0, 0.12, mossOn(x, u) - mossOn(x, u + 1.5));
    if (bed.what === "floor") {
      // Out from the stone's foot over the floor, thinning to nothing a few points out; and none before the
      // lantern's light on the floor (wood.js, `pool`).
      const out = stoneIn(x, u) - 1;
      const reach = 0.9 + 0.5 * fbm(x / 9 + 7, u / 4);
      if (out > reach) return null;
      when += 0.25 * out / reach;
      thick *= 1 - 0.6 * out / reach;
      const warm = smooth(FROST_WARM_X - 22, FROST_WARM_X, x + 8 * fbm(u / 3, x / 7));
      if (warm >= 1) return null;
      when += 0.5 * warm;
      thick *= 1 - warm;
    }
  } else if (bed.what === "stone") {
    // Bare rock holds its warmth longer than moss: later and sparse, a little on the faces turned up to the sky and
    // in the rough of its grain, and on its pale lip.
    const up = stoneUp(x, u);
    const rough = smooth(0.1, 0.6, fbm(x / 4 + 9, u / 3) + 0.4 * (vnoise(x / 1.1, u / 1.2) - 0.5));
    when += 0.12 - 0.14 * up;
    thick = 0.08 + 0.3 * up * rough + 0.25 * rough;
  } else {
    // Bark: never on the near stem at the window's edge, nor on the two stems the lantern's light lies on (its warmth,
    // and its light climbing them under the question would come and go over a frost cell); only round a stem's foot,
    // later and thinner than the stone, in the edges of its furrows.
    const s = bed.stem;
    if (s === NEAR || Math.abs(s.x - PLACE.fire.x) < 60) return null;
    when += 0.12 + 0.4 * smooth(s.foot + 10, s.foot + 40, u);
    thick = 0.2 + 0.25 * smooth(0.35, 0.7, tuft);
  }
  if (bed.what === "moss" || bed.what === "stone") {
    // Under the stone's belly, sheltered from the sky, it thins out toward the foot.
    const belly = smooth(STONE.foot + 4.5, STONE.foot + 14, u + 3 * fbm(x / 5, 2.7));
    if (belly <= 0) return null;
    when += 0.2 * (1 - belly);
    thick *= belly;
  }
  // The crystal's warm heart keeps a ring round its root clear, its edge ragged.
  const heart = Math.hypot((x - PLACE.root.x) / 1.4, u - PLACE.root.u);
  if (heart < FROST_HEART + 2.5 * fbm(x / 3, u / 3)) return null;
  return when > 1 ? null : { when, thick };
}
// How far the stone's face at (x, u) turns up to the sky, 0…1, as its tone is lit (`stoneTone`).
function stoneUp(x, u) {
  const b = STONE;
  const dx = (x - b.x) / b.rx, du = Math.max(0, (u - b.foot) / b.h);
  const nz = Math.sqrt(Math.max(0, 1 - Math.min(1, dx * dx * 0.8 + du * du * 0.9)));
  const n = norm([dx * 1.1, 0.3 + du * 1.4, nz * 0.8]);
  return Math.max(0, n[1]);
}

// How thick the frost lies at most, the share of a cell its dots cover where it is thickest.
const FROST_CRUST = 0.5;

// 18: the frost, in parts, after the stone it lies on and before the spirits, who walk over it, and the lantern's light.
function drawFrost(g, S) {
  // Its cells, each with its stage, worked out once.
  let cells = null;
  g.toneParts("frost", FROST_PARTS, {}, (f, k) => {
    if (cells === null) {
      cells = [];
      eachCellIn(f, 30, 236, 0, FROST_TOP + 14, (i, j, x, u) => {
        const bed = fullAt(x, u);
        const at = bed && frostAt(x, u, bed);
        if (at) cells.push({ i, j, x, u, when: at.when, thick: at.thick });
      });
    }
    const stage = (k + 1) / FROST_PARTS;
    for (const c of cells) {
      if (c.when > stage) continue;
      // How long it has stood here, in stages: from a few pale dots to a fur of them.
      const age = clamp((stage - c.when) * 2.5, 0, 1);
      const cover = FROST_CRUST * c.thick * (0.22 + 0.78 * age) * (0.75 + 0.5 * h2(c.x * 0.93, c.u * 1.31));
      lay(f, c.i, c.j, S.frost, 0.7 + 0.3 * age, cover);
    }
  }).follows({ what: "count", of: "waited", line: FROST_LINE, inertia: FROST_INERTIA });
}
