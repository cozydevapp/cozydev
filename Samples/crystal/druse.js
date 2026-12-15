// The druse: a cluster of quartz grown on the stone at the core, with the day's work, and the dust it gives off while
// the agents are busy.
//
// A real druse (quartz, amethyst) is a crust of crystals on a rock, each crystal fixed by its foot and free at its top:
// a hexagonal prism, its faces striated across, ending in a point of six faces that are two rhombohedra, three large
// faces and three smaller ones between them, each leaning about 38° from the shaft's axis. The thick shafts lean out
// from where they began, the tallest nearly upright; small ones crowd at their feet. The colour and the clear lie in the
// tips, the foot is milky and dull; light goes in through a face and comes back out of another, so a face is one even
// tone, a mirror that flashes as the eye moves past it.
//
// The rule (`druse(seed, spacing)`): three to seven thick shafts lean outward from one root, each a hexagonal prism and
// a six-faced tip, and small ones bud at their foot once the thick ones stand. A shaft grows by steps of at most 6 pt:
// each step its ring of wall, row by row from below, then its new tip; the tips it has outgrown stay inside it, hidden
// by the wall, since the nearest point wins a tone cell. Points are only ever added (a cloud draws its first share), so
// the order they are written in is the order they grew, and the form is whole at every share: the first steps of the
// thick shafts together are the seed, stubs at the root; then they lengthen together, the small ones bud, and the
// tallest's last tip is the last thing written. A point that lies inside another shaft as it stands when the point is
// added is not laid, nor one under the stone's top, nor (with the sway) one on a face the sway never turns to the eye.
//
// Units: points, x to the right, y up from the root on the stone (PLACE.root), z away from the eye; the cloud is laid in
// world units of `DRUSE_SCALE` points at the root's distance, so the camera, looking at the root, draws a point of the
// druse a point of the canvas there.

// The camera: 30° over the canvas's height, 20 units from the root and 9° over it looking down at it, so a facet of a
// tip's top catches the eye. Its look lands on the root, which stays still as it sways.
const DRUSE_FOV = 30, DRUSE_DISTANCE = 20, DRUSE_PITCH = 9 * Math.PI / 180;
const DRUSE_SCALE = HEIGHT / 2 / Math.tan(DRUSE_FOV / 2 * Math.PI / 180) / DRUSE_DISTANCE;  // points a world unit
const DRUSE_EYE = [0, DRUSE_DISTANCE * Math.sin(DRUSE_PITCH), -DRUSE_DISTANCE * Math.cos(DRUSE_PITCH)];
// The light from the gap's side, up and to the right and a little toward the eye; it does not move with the motion.
const DRUSE_LIGHT = [0.7, 0.6, -0.4];
// `motion`: `turn`, once in 60 s about the root, every facet laid; or `sway`, 5° to each side over 36 s, the facets the
// sway never shows left out.
const DRUSE_MOTION = cozy.value("motion", "turn");
if (DRUSE_MOTION !== "sway" && DRUSE_MOTION !== "turn") throw new Error("motion is sway or turn, not " + DRUSE_MOTION);
const SWAY_DEGREES = 5, SWAY_SECONDS = 36, TURN_SECONDS = 60;
// Three quarters of the densest tone cell (C6): density 1's is a point.
const DRUSE_SPACING = 0.75;
// The longest a shaft grows in one step, and the share of a thick shaft's prism that is its warm heart.
const STEP = 6, HEART = 0.22;
// The front: the last points drawn, the growing tip, lifted and feeding the near reach while the agents work.
const FRONT = 600;

// The thick shafts' and the small ones' sizes for a seed: where each stands, its lean from upright and the side it
// leans to (0 toward +x, 90 away from the eye), its circumradius, its prism's length, the turn of its faces and how far
// its apex lies off its axis (so the large faces of one rhombohedron are larger than the other's).
function druseShafts(seed) {
  const r = mulberry(seed * 7919 + 17);
  const thick = 3 + Math.floor(r() * 5);
  const shafts = [];
  const start = r() * 360;
  for (let k = 0; k < thick; k++) {
    const tallest = k === 0;
    // The others fan round the tallest a golden turn apart, so none stands straight behind another.
    const toward = tallest ? r() * 360 : start + k * 137.5 + (r() - 0.5) * 30;
    const lean = tallest ? 3 + r() * 5 : 16 + r() * 22;
    const radius = tallest ? 11 + r() * 2 : 6 + r() * 4.5;
    const length = tallest ? 80 + r() * 8 : 28 + r() * 36;
    shafts.push(shaft(toward, lean, radius, length, tallest ? 1.5 : 4 + r() * 4, r, false));
  }
  // The small ones bud at the thick ones' foot, pointing out and up.
  const small = 4 + Math.floor(r() * 4);
  for (let k = 0; k < small; k++) {
    const toward = start + 60 + k * 360 / small + (r() - 0.5) * 40;
    shafts.push(shaft(toward, 32 + r() * 22, 2.8 + r() * 2.6, 9 + r() * 13, 12 + r() * 9, r, true));
  }
  return shafts;
}
function shaft(toward, lean, radius, length, out, r, small) {
  const t = toward * Math.PI / 180, l = lean * Math.PI / 180;
  const axis = [Math.sin(l) * Math.cos(t), Math.cos(l), Math.sin(l) * Math.sin(t)];
  // Its foot a little out from the root the way it leans, and sunk under the stone's top so none stands on a line.
  const root = [Math.cos(t) * out, -3, Math.sin(t) * out];
  const u = norm(cross(axis, Math.abs(axis[0]) < 0.9 ? [1, 0, 0] : [0, 0, 1])), w = cross(axis, u);
  const apothem = radius * Math.cos(Math.PI / 6);
  return { root, axis, u, w, radius, length, small, twist: r() * 60,
    off: [(r() - 0.5) * 0.3, (r() - 0.5) * 0.3], tip: apothem / Math.tan(38.2 * Math.PI / 180), apothem,
    steps: Math.max(1, Math.ceil(length / STEP)), seed: r() };
}
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const add3 = (a, b, s = 1) => [a[0] + b[0] * s, a[1] + b[1] * s, a[2] + b[2] * s];

// Whether p lies inside a shaft grown to `grown` of its prism by more than `margin` points.
function insideShaft(s, grown, p, margin) {
  if (grown <= 0) return false;
  const d = add3(p, s.root, -1), t = dot(d, s.axis);
  if (t <= 0 || t >= grown + s.tip) return false;
  const off = add3(d, s.axis, -t);
  // The hexagon's own edge: its apothem along the nearest face's normal.
  const a = Math.atan2(dot(off, s.w), dot(off, s.u)) * 180 / Math.PI - s.twist;
  const face = ((a % 60) + 60) % 60 - 30;
  const across = Math.hypot(off[0], off[1], off[2]) * Math.cos(face * Math.PI / 180);
  const room = t <= grown ? s.apothem : s.apothem * (1 - (t - grown) / s.tip);
  return across < room - margin;
}

// Whether a face whose normal is `n` is ever turned to the eye in the motion: with the turn every face is.
function faceShown(n) {
  if (DRUSE_MOTION === "turn") return true;
  for (const deg of [-SWAY_DEGREES, 0, SWAY_DEGREES]) {
    const a = deg * Math.PI / 180, c = Math.cos(a), s = Math.sin(a);
    const e = norm([c * DRUSE_EYE[0] - s * DRUSE_EYE[2], DRUSE_EYE[1], s * DRUSE_EYE[0] + c * DRUSE_EYE[2]]);
    if (dot(n, e) > -0.12) return true;
  }
  return false;
}

// The druse's points in the order they grew: {x, y, z, normal, light, heart} in points about the root.
function druse(seed, spacing) {
  const shafts = druseShafts(seed);
  // Each step of each shaft, with the time it grows at: the thick ones' first steps together are the seed at 0, their
  // other steps spread over 0…1, the tallest last at a tie; the small ones bud from 0.35 to 0.8.
  const steps = [];
  shafts.forEach((s, n) => {
    for (let i = 1; i <= s.steps; i++) {
      const share = s.steps === 1 ? 1 : (i - 1) / (s.steps - 1);
      const time = s.small ? 0.35 + 0.45 * i / s.steps : share;
      steps.push({ n, i, time, rank: s.small ? 0 : s.length });
    }
  });
  steps.sort((a, b) => a.time - b.time || a.rank - b.rank || a.n - b.n || a.i - b.i);
  // How far each shaft's prism has grown, as the steps are laid.
  const grown = shafts.map(() => 0);
  const out = [];
  // The stone's top under each quarter point across the druse, over the root's height.
  const stoneTop = [];
  for (let q = 0; q <= 480; q++) {
    const top = PLACE.stoneTop(PLACE.root.x + q / 4 - 60);
    stoneTop.push(top === null ? 0 : top - PLACE.root.u);
  }
  for (const st of steps) {
    const s = shafts[st.n], n = st.n;
    const lay = (p, normal, light, heart) => {
      // Not under the stone's top, which stands at the root's height there or lower.
      if (p[1] < stoneTop[clamp(Math.round((p[0] + 60) * 4), 0, 480)] + 0.3) return;
      for (let m = 0; m < shafts.length; m++) if (m !== n && insideShaft(shafts[m], grown[m], p, 0.4)) return;
      out.push({ x: p[0], y: p[1], z: p[2], normal, light: clamp(light, 0, 1), heart });
    };
    const from = (st.i - 1) * s.length / s.steps, to = st.i * s.length / s.steps;
    const corner = (k, t) => {
      const a = (s.twist + k * 60) * Math.PI / 180;
      return add3(add3(s.root, s.axis, t), add3(s.u.map((v) => v * Math.cos(a)), s.w, Math.sin(a)), s.radius);
    };
    // The facets' own brightness: each a little apart from its neighbours, the tip's two rhombohedra apart.
    const facetLight = (k) => 0.84 + 0.12 * h3(seed + n, k, 3);
    // The ring of wall, row by row from below, every shown face at each row.
    const rowsAlong = Math.max(1, Math.round((to - from) / spacing));
    const across = Math.ceil(s.radius / spacing);
    const faces = [];
    for (let k = 0; k < 6; k++) {
      const a = (s.twist + (k + 0.5) * 60) * Math.PI / 180;
      const normal = norm(add3(s.u.map((v) => v * Math.cos(a)), s.w, Math.sin(a)));
      if (faceShown(normal)) faces.push({ k, normal });
    }
    for (let j = 0; j < rowsAlong; j++) {
      const t = from + (j + 0.5) * (to - from) / rowsAlong;
      // Striations across the face: a faint step of light every few points up the prism.
      const stria = 0.04 * Math.sin(t * 1.9 + s.seed * 9);
      for (const f of faces) {
        const p0 = corner(f.k, t), p1 = corner(f.k + 1, t);
        for (let i = 0; i < across; i++) {
          // The heart's top is ragged, the milky foot thinning into the clear in flecks.
          const heart = !s.small && t / s.length < HEART * (0.55 + 0.9 * h3(n * 31 + f.k, i * 0.7, t * 0.9));
          lay(add3(p0, add3(p1, p0, -1), (i + 0.5) / across), f.normal, facetLight(f.k) + stria, heart);
        }
      }
    }
    grown[n] = to;
    // The new tip: six faces from the top's ring to the apex, row by row up toward it.
    const apex = add3(add3(add3(s.root, s.axis, to + s.tip), s.u, s.off[0] * s.radius), s.w, s.off[1] * s.radius);
    const tipFaces = [];
    for (let k = 0; k < 6; k++) {
      const q0 = corner(k, to), q1 = corner(k + 1, to);
      let normal = norm(cross(add3(q1, q0, -1), add3(apex, q0, -1)));
      const side = norm(add3(add3(q0, q1), add3(s.root, s.axis, to), -2));
      if (dot(normal, side) < 0) normal = normal.map((v) => -v);
      if (faceShown(normal)) tipFaces.push({ k, q0, q1, normal });
    }
    const height = Math.hypot(...add3(apex, add3(corner(0, to), corner(1, to)).map((v) => v / 2), -1));
    const rowsUp = Math.max(1, Math.ceil(height / spacing));
    for (let m = 0; m < rowsUp; m++) {
      const at = (m + 0.5) / rowsUp;
      for (const f of tipFaces) {
        const edge = add3(f.q1, f.q0, -1), from0 = add3(f.q0, add3(apex, f.q0, -1), at);
        const count = Math.max(1, Math.ceil(Math.hypot(...edge) * (1 - at) / spacing));
        // The larger rhombohedron's faces a little brighter than the smaller's.
        const light = facetLight(6 + f.k) * (f.k % 2 ? 0.92 : 1.04);
        // A third of a point in under its face, so once outgrown its foot never wins a tone cell from the wall
        // that stands round it at the same depth.
        for (let q = 0; q < count; q++) {
          lay(add3(add3(from0, edge, (1 - at) * (q + 0.5) / count), f.normal, -0.35), f.normal, light, false);
        }
      }
    }
  }
  return out;
}

// The camera's view of a druse point turned by `angle` (radians) about the vertical through the root: where it lands on
// the canvas, x from its left and u up from its floor, as the cloud's camera draws it (fov over the canvas's height, the
// look landing on the root, drawn at `PLACE.root`).
const DRUSE_FOCAL = HEIGHT / 2 / Math.tan(DRUSE_FOV / 2 * Math.PI / 180);
const DRUSE_FORWARD = norm(DRUSE_EYE.map((v) => -v));
const DRUSE_UP = [0, DRUSE_FORWARD[2], -DRUSE_FORWARD[1]];
function druseOnCanvas(p, angle) {
  const c = Math.cos(angle), s = Math.sin(angle);
  const d = [(c * p.x + s * p.z) / DRUSE_SCALE - DRUSE_EYE[0], p.y / DRUSE_SCALE - DRUSE_EYE[1],
    (-s * p.x + c * p.z) / DRUSE_SCALE - DRUSE_EYE[2]];
  const depth = dot(d, DRUSE_FORWARD);
  return [PLACE.root.x + d[0] / depth * DRUSE_FOCAL, PLACE.root.u + dot(d, DRUSE_UP) / depth * DRUSE_FOCAL];
}

// 17: the crystal, the day's druse, growing with the day's work (C8), turning under a light that stays (C7). Each weekday
// grows its own from a seed of its own, Monday first; Sunday's has no `when` and is the group's last, so a scene with
// no work day yet shows it. Each was looked at grown and at a quarter, and each has a character of its own: Monday a
// fan of five leaning left, Tuesday a trident, Wednesday a wide fan of four, Thursday a tall middle over a crowd of six,
// Friday a broad crowd of seven, Saturday a tight tall bundle, Sunday a sparse three with tufts at its foot. Seeds that
// gave a single spike with a companion (25) or a twin of another day's (29 of Monday's, 35 of Friday's) were left out.
const FORMS = [
  { name: "crystal-1", seed: 12 },
  { name: "crystal-2", seed: 15 },
  { name: "crystal-3", seed: 18 },
  { name: "crystal-4", seed: 17 },
  { name: "crystal-5", seed: 33 },
  { name: "crystal-6", seed: 13 },
  { name: "crystal-7", seed: 26 },
];
// A form's points, grown once for the bake: the crystal and the new day's outline both read them.
const DRUSE_POINTS = {};
function formPoints(seed) {
  if (!DRUSE_POINTS[seed]) DRUSE_POINTS[seed] = druse(seed, DRUSE_SPACING);
  return DRUSE_POINTS[seed];
}
// A form keeps to where a grown form can reach (`PLACE.crystalBox`) at every angle of its turn, so the lantern beside it
// and the air over it, which the dust rises through, are never crossed: refused at the bake, read every 6° on every
// seventh point.
function keepsToItsBox(name, points) {
  const box = PLACE.crystalBox;
  for (let a = 0; a < 360; a += 6) {
    for (let k = 0; k < points.length; k += 7) {
      const [x, u] = druseOnCanvas(points[k], a * Math.PI / 180);
      if (x < box.x0 || x > box.x1 || u > box.u1) {
        throw new Error(`${name}: a point reaches x ${x.toFixed(1)}, u ${u.toFixed(1)} at ${a}° of the turn, outside the crystal's box`);
      }
    }
  }
}
function drawCrystals(g, S) {
  const r = PLACE.root;
  const motion = DRUSE_MOTION === "turn" ? { turn: { period: TURN_SECONDS } }
    : { sway: { degrees: SWAY_DEGREES, period: SWAY_SECONDS } };
  const camera = g.camera({ eye: DRUSE_EYE, look: [0, 0, 0], fov: DRUSE_FOV, centre: [r.x, HEIGHT - r.u], motion });
  FORMS.forEach((form, n) => {
    const points = formPoints(form.seed);
    keepsToItsBox(form.name, points);
    const cloud = g.cloud(form.name, {
      camera, sizeAt: DRUSE_DISTANCE, unit: 1 / 2048, fog: [DRUSE_DISTANCE - 0.5, 10], light: DRUSE_LIGHT,
      ambient: 0.12, back: 0.4, tone: S.facet, front: { points: FRONT, lift: 0.45, emit: { strength: 1.2, reach: "near" } },
    }, (c) => {
      for (const p of points) {
        c.point(p.x / DRUSE_SCALE, p.y / DRUSE_SCALE, p.z / DRUSE_SCALE,
          { light: p.light, normal: p.normal, tone: p.heart ? S.heart : S.facet });
      }
    }).either("crystal");
    if (n < FORMS.length - 1) cloud.when(`in:weekday:${n + 1}:${n + 1}`);
    cloud
      .follows({ what: "points", of: "worked", line: [[0, 0.03], [1, 0.45], [3, 0.8], [6, 1]], inertia: 4 })
      .follows({ what: "front", of: "activity", line: [[0, 0], [0.15, 0.25], [1, 1]], inertia: 1 })
      .follows({ what: "gloss", of: { pulse: "commit", seconds: 2 }, line: [[0, 1], [1, 3.5]] })
      .follows({ what: "light", of: "moonlight", line: [[0, 0.45], [1, 1]], inertia: 3 });
  });
}

// 20: the dust (C16), fine pale grains rising off the crystal while the agents work: none while no tab works, a few
// while one works in silence, many at an event.
function drawDust(g, S, ink) {
  const r = PLACE.root;
  // Born anywhere from 26 pt over the root to well over the tallest tip (156 pt over it), 60 pt across.
  const column = Math.floor((r.x - 30) / CW), row = Math.floor((HEIGHT - r.u - 156) / CW);
  g.particles({
    name: "dust", count: 60, area: { column, row, columns: Math.round(60 / CW), rows: Math.round(130 / CW) },
    velocity: [0, -1.6], spread: 0.5, life: 5, fade: [0.3, 0.5], sway: { amount: 1, period: 7 }, mark: "dot",
    ink: ink.facetBright, free: { size: 0.75, sizeSpread: 0.5, add: true },
  }).follows({ param: "count", of: "activity", line: [[0, 0], [0.15, 6], [1, 60]], inertia: 1 });
}

// 21: the new day (C15). The work day turns and the forms' follows stand at once at the new day's seed, so yesterday's
// druse would be gone in a tick; this clip covers that tick. It cannot know which form stood nor how far it had grown,
// so it is one burst in the rough outline of a grown druse: the canvas's 2-pt cells that at least three of the seven grown
// forms cover at rest. At its first frame the outline stands in pale lavender dots where the form stood, brighter where
// more forms stand; they lift off from the top down, rising faster as they go, drifting a little, warming to a pale
// cream gold as the morning catches them and thinning out, all gone in four seconds, while the new day's seed stands
// at the root. They keep to the crystal's box across, so they never reach the lantern beside it.
const NEW_DAY_SECONDS = 4, NEW_DAY_EVERY = 2, NEW_DAY_STEP = 2;
function drawNewDay(g, S) {
  const box = PLACE.crystalBox, cell = NEW_DAY_STEP;
  // How many of the grown forms cover each 2-pt cell at rest.
  const cover = new Map();
  for (const form of FORMS) {
    const seen = new Set(), points = formPoints(form.seed);
    for (let k = 0; k < points.length; k += 3) {
      const [x, u] = druseOnCanvas(points[k], 0);
      seen.add(Math.floor(x / cell) * 4096 + Math.floor(u / cell));
    }
    for (const key of seen) cover.set(key, (cover.get(key) || 0) + 1);
  }
  let low = Infinity, high = -Infinity;
  const homes = [];
  for (const [key, n] of cover) {
    if (n < 3) continue;
    const ci = Math.floor(key / 4096), cu = key - ci * 4096;
    // About half the outline's cells carry a dot, so it reads as dots and not as the form again.
    if (h2(ci * 1.37, cu * 0.71) > 0.5) continue;
    const x = (ci + 0.5) * cell, u = (cu + 0.5) * cell;
    homes.push({ x, u, ci, cu, n });
    low = Math.min(low, u); high = Math.max(high, u);
  }
  const dots = homes.map((d) => {
    const a = h2(d.ci + 0.3, d.cu + 7.1), b = h2(d.ci + 5.9, d.cu + 2.3), c = h2(d.ci + 9.4, d.cu + 4.4);
    // The top leaves first, the foot last.
    const delay = 0.1 + 1.3 * (1 - (d.u - low) / (high - low)) + 0.3 * a;
    return {
      x: d.x, u: d.u, delay, life: Math.min(2.2 + 0.6 * b, NEW_DAY_SECONDS - 0.1 - delay),
      speed: 7 + 7 * c, drift: (b - 0.5) * 4, phase: a * TAU, keep: c, rest: 0.45 + 0.04 * d.n,
    };
  });
  g.toneClip("new-day", { seconds: NEW_DAY_SECONDS, every: NEW_DAY_EVERY, step: NEW_DAY_STEP }, (f, k) => {
    const t = k * NEW_DAY_EVERY / 24;
    const w = f.cell.width, h = f.cell.height;
    for (const d of dots) {
      const age = t - d.delay;
      if (age > d.life) continue;
      let x = d.x, u = d.u, tone = d.rest;
      if (age > 0) {
        const share = age / d.life;
        // Thinning: each dot drops out at its own share of its life, the last ones near its end.
        if (share > 0.45 + 0.55 * d.keep) continue;
        u += d.speed * age + 6 * age * age;
        x = clamp(x + d.drift * age + 1.5 * Math.sin(d.phase + age * 2.4), box.x0 + 1, box.x1 - 3);
        // Up to the morning's gold over the first third of its rise, then paling back as it thins.
        tone = share < 0.3 ? mix(d.rest, 1, share / 0.3) : 1 - 0.4 * (share - 0.3) / 0.7;
      }
      const i = Math.floor(x / w), j = Math.floor((HEIGHT - u) / h);
      if (i < 0 || i >= f.columns || j < 0 || j >= f.rows) continue;
      f.tone(i, j, { surface: S.dawn, tone });
    }
  }).on("newDay");
}
