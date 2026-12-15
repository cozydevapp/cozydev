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

// 17: the crystal, the day's druse, growing with the day's work (C8), turning under a light that stays (C7).
const FORMS = [{ name: "crystal-1", seed: 12 }];
function drawCrystals(g, S) {
  const r = PLACE.root;
  const motion = DRUSE_MOTION === "turn" ? { turn: { period: TURN_SECONDS } }
    : { sway: { degrees: SWAY_DEGREES, period: SWAY_SECONDS } };
  const camera = g.camera({ eye: DRUSE_EYE, look: [0, 0, 0], fov: DRUSE_FOV, centre: [r.x, HEIGHT - r.u], motion });
  for (const form of FORMS) {
    const points = druse(form.seed, DRUSE_SPACING);
    g.cloud(form.name, {
      camera, sizeAt: DRUSE_DISTANCE, unit: 1 / 2048, fog: [DRUSE_DISTANCE - 0.5, 10], light: DRUSE_LIGHT,
      ambient: 0.12, back: 0.4, tone: S.facet, front: { points: FRONT, lift: 0.45, emit: { strength: 1.2, reach: "near" } },
    }, (c) => {
      for (const p of points) {
        c.point(p.x / DRUSE_SCALE, p.y / DRUSE_SCALE, p.z / DRUSE_SCALE,
          { light: p.light, normal: p.normal, tone: p.heart ? S.heart : S.facet });
      }
    }).either("crystal")
      .follows({ what: "points", of: "worked", line: [[0, 0.03], [1, 0.45], [3, 0.8], [6, 1]], inertia: 4 })
      .follows({ what: "front", of: "activity", line: [[0, 0], [0.15, 0.25], [1, 1]], inertia: 1 })
      .follows({ what: "gloss", of: { pulse: "commit", seconds: 2 }, line: [[0, 1], [1, 3.5]] })
      .follows({ what: "light", of: "moonlight", line: [[0, 0.45], [1, 1]], inertia: 3 });
  }
}

// 20: the dust (C16), fine pale grains rising off the crystal while the agents work: none while no tab works, a few
// while one works in silence, many at an event.
function drawDust(g, S, ink) {
  const r = PLACE.root;
  // Born anywhere from the root's height to well over the tallest tip, 60 pt across.
  const column = Math.floor((r.x - 30) / CW), row = Math.floor((HEIGHT - r.u - 156) / CW);
  g.particles({
    name: "dust", count: 60, area: { column, row, columns: Math.round(60 / CW), rows: Math.round(130 / CW) },
    velocity: [0, -1.6], spread: 0.5, life: 5, fade: [0.3, 0.5], sway: { amount: 1, period: 7 }, mark: "dot",
    ink: ink.facetBright, free: { size: 0.75, sizeSpread: 0.5, add: true },
  }).follows({ param: "count", of: "activity", line: [[0, 0], [0.15, 6], [1, 60]], inertia: 1 });
}
