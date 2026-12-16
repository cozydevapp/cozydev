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
// The rule (`druse(seed, spacing, kind)`): thick shafts stand from one root in the silhouette `kind` gives them
// (`druseShafts`), each a hexagonal prism and a six-faced tip, and small ones bud at their foot once the thick ones stand. A shaft grows by steps of at most 6 pt:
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
// The longest a shaft grows in one step, and how high over the stone a thick shaft's warm heart reaches: the lowest two
// to three points of it, its top ragged.
const STEP = 6, HEART = 2;
// The front: the last points drawn, the growing tip, lifted and feeding the near reach while the agents work.
const FRONT = Math.round(600 * DRUSE_SIZE * DRUSE_SIZE);

// The thick shafts' and the small ones' sizes for a seed and a silhouette (`kind`): where each stands, its lean from
// upright and the side it leans to (0 toward +x, 90 away from the eye), its circumradius, its prism's length, the turn of
// its faces and how far its apex lies off its axis (so the large faces of one rhombohedron are larger than the other's).
// Each weekday has a silhouette of its own, so the seven are seven forms and not one form seven times:
// - `lean` and `spire`, the rule as it began: a tallest nearly upright with the others fanning round it a golden turn
//   apart. Monday's seed leans its others to the left; Sunday's stands as the tall spire.
// - `squat`: three or four short thick shafts leaning out, under 0.6 of the others' height.
// - `twin`: two equal tall shafts leaning apart, with a short one or two between them.
// - `fan`: five of a height leaning across the picture from −30° to +30°, none standing over the rest.
// - `off`: the largest shaft stands off the root and leans 25° to one side, the short ones on the other.
// - `comb`: a low row of many short shafts across the root.
// The small ones bud at the thick ones' foot in every kind.
function druseShafts(seed, kind = "lean") {
  const r = mulberry(seed * 7919 + 17);
  const shafts = [];
  // The rule as it began draws its count before its turn, so Monday's and Sunday's seeds stand as they were.
  const thick = kind === "lean" || kind === "spire" ? 3 + Math.floor(r() * 5) : 0;
  const start = r() * 360;
  if (kind === "lean" || kind === "spire") {
    for (let k = 0; k < thick; k++) {
      const tallest = k === 0;
      // The others fan round the tallest a golden turn apart, so none stands straight behind another.
      const toward = tallest ? r() * 360 : start + k * 137.5 + (r() - 0.5) * 30;
      const lean = tallest ? 3 + r() * 5 : 16 + r() * 22;
      const radius = tallest ? 11 + r() * 2 : 6 + r() * 4.5;
      // Only the spire stands over the rest; a leaning druse's tallest is four fifths of the spire's, so it never stands
      // more than half again over its neighbours.
      const length = (tallest ? 80 + r() * 8 : 28 + r() * 36) * (tallest && kind === "lean" ? 0.8 : 1);
      shafts.push(shaft(toward, lean, radius, length, tallest ? 1.5 : 4 + r() * 4, r, false));
    }
  } else if (kind === "squat") {
    const count = 3 + Math.floor(r() * 2);
    for (let k = 0; k < count; k++) {
      shafts.push(shaft(start + k * 360 / count + (r() - 0.5) * 40, 14 + r() * 20, 8.5 + r() * 2.5, 24 + r() * 16,
        2.5 + r() * 3, r, false));
    }
  } else if (kind === "twin") {
    const length = 70 + r() * 6;
    shafts.push(shaft(start, 9 + r() * 4, 10 + r() * 1.5, length, 2.5, r, false));
    shafts.push(shaft(start + 180 + (r() - 0.5) * 20, 9 + r() * 4, 10 + r() * 1.5, length * (0.97 + r() * 0.06), 2.5, r,
      false));
    const between = 1 + Math.floor(r() * 2);
    for (let k = 0; k < between; k++) {
      shafts.push(shaft(start + 90 + k * 180 + (r() - 0.5) * 40, 18 + r() * 14, 6 + r() * 2, 20 + r() * 14,
        3 + r() * 2, r, false));
    }
  } else if (kind === "fan") {
    // Across the picture at rest: lean to +x (toward 0) or −x (toward 180), a little toward or away from the eye.
    for (const across of [-30, -15, 0, 15, 30]) {
      const toward = (across < 0 ? 180 : 0) + (r() - 0.5) * 30;
      shafts.push(shaft(toward, Math.abs(across) + (r() - 0.5) * 6, 7 + r() * 2, 46 + r() * 14, 2 + Math.abs(across) / 8,
        r, false));
    }
  } else if (kind === "off") {
    shafts.push(shaft(start, 23 + r() * 3, 9.5 + r() * 1, 58 + r() * 8, 3, r, false));
    const others = 3 + Math.floor(r() * 2);
    for (let k = 0; k < others; k++) {
      shafts.push(shaft(start + 180 + (k - (others - 1) / 2) * 45 + (r() - 0.5) * 20, 14 + r() * 22, 6 + r() * 3,
        26 + r() * 20, 3 + r() * 3, r, false));
    }
  } else if (kind === "comb") {
    // A row across the root, each foot on the stone at its own place, leaning a little out from the row's middle.
    const count = 9 + Math.floor(r() * 4);
    for (let k = 0; k < count; k++) {
      const along = -12 + 24 * (k + 0.5) / count + (r() - 0.5) * 1.5, deep = (r() - 0.5) * 8;
      shafts.push(shaft(along < 0 ? 180 : 0, 4 + Math.abs(along) * 0.9 + r() * 6, 4.2 + r() * 2, 14 + r() * 14, 0, r,
        false, [along, deep]));
    }
  } else {
    throw new Error("a druse's kind is lean, spire, squat, twin, fan, off or comb, not " + kind);
  }
  // The small ones bud at the thick ones' foot, pointing out and up.
  const small = 4 + Math.floor(r() * 4);
  for (let k = 0; k < small; k++) {
    const toward = start + 60 + k * 360 / small + (r() - 0.5) * 40;
    shafts.push(shaft(toward, 32 + r() * 22, 2.8 + r() * 2.6, 9 + r() * 13, 12 + r() * 9, r, true));
  }
  return shafts;
}
// A shaft's sizes are the rule's own numbers times `DRUSE_SIZE` (wood.js), the druse's size in the strip.
function shaft(toward, lean, radius0, length0, out0, r, small, at0) {
  const radius = radius0 * DRUSE_SIZE, length = length0 * DRUSE_SIZE, out = out0 * DRUSE_SIZE;
  const at = at0 && [at0[0] * DRUSE_SIZE, at0[1] * DRUSE_SIZE];
  const t = toward * Math.PI / 180, l = lean * Math.PI / 180;
  const axis = [Math.sin(l) * Math.cos(t), Math.cos(l), Math.sin(l) * Math.sin(t)];
  // Its foot a little out from the root the way it leans (or where it is set), and sunk under the stone's top so none
  // stands on a line.
  const root = at ? [at[0], -3, at[1]] : [Math.cos(t) * out, -3, Math.sin(t) * out];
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

// A point's own light across its face, as the scene's other things are shaded: light goes into a facet at one edge and
// leaves it darker at the other, so each face runs from shadow to light across its width (`across`, 0…1 from one edge
// to the other) and is lighter up toward the tip (`up`); its last point at the lit edge catches the light as a bright
// line, so where the moon or the lantern falls on a face its edge flashes in dots. The facet surface weaves these
// tones in the scene's ordered dither, so a face is a ramp of dots and not a flat fill; which faces are lit, and how
// much, still comes from their normals as the form turns.
const FACE_SHADE = 0.42, FACE_EDGE = 0.86, FACE_CATCH = 0.2;
function faceRamp(light, across, up) {
  const ramp = (1 - FACE_SHADE) + FACE_SHADE * smooth(0, 1, across);
  const edge = across > FACE_EDGE ? FACE_CATCH : 0;
  return light * ramp * up + edge;
}

// The druse's points in the order they grew: {x, y, z, normal, light, heart} in points about the root; `shafts`; and
// `apexes`, every tip a step laid {x, y, z, n, small, laid, until}: it stands whole once `laid` points are drawn, until
// `until` are, when its shaft grows past it; `tips`, each shaft's last.
function druse(seed, spacing, kind = "lean") {
  const shafts = druseShafts(seed, kind);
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
  const out = [], tips = [], apexes = [], current = [];
  // The stone's top under each quarter point across the druse, over the root's height.
  const stoneTop = [];
  for (let q = 0; q <= 480; q++) {
    const top = PLACE.stoneTop(PLACE.root.x + q / 4 - 60);
    stoneTop.push(top === null ? 0 : top - PLACE.root.u);
  }
  for (const st of steps) {
    const s = shafts[st.n], n = st.n;
    // The tip this shaft showed is outgrown from here on.
    if (current[n]) current[n].until = out.length;
    const lay = (p, normal, light, ragged) => {
      // Not under the stone's top, which stands at the root's height there or lower.
      const top = stoneTop[clamp(Math.round((p[0] + 60) * 4), 0, 480)];
      if (p[1] < top + 0.3) return;
      for (let m = 0; m < shafts.length; m++) if (m !== n && insideShaft(shafts[m], grown[m], p, 0.4)) return;
      // The heart, a thick shaft's milky foot, only its lowest points over the stone.
      const heart = ragged !== false && p[1] - top < HEART * (0.75 + 0.75 * ragged);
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
      // Up the prism the clear gathers toward the tip: a face is a little lighter high than at its milky foot.
      const up = mix(0.86, 1.04, clamp(t / Math.max(1, s.length), 0, 1));
      for (const f of faces) {
        const p0 = corner(f.k, t), p1 = corner(f.k + 1, t);
        for (let i = 0; i < across; i++) {
          // The heart's top is ragged, the milky foot thinning into the clear in flecks.
          const ragged = s.small ? false : h3(n * 31 + f.k, i * 0.7, t * 0.9);
          lay(add3(p0, add3(p1, p0, -1), (i + 0.5) / across), f.normal, faceRamp(facetLight(f.k) + stria, (i + 0.5) / across, up),
            ragged);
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
          lay(add3(add3(from0, edge, (1 - at) * (q + 0.5) / count), f.normal, -0.35), f.normal,
            faceRamp(light, (q + 0.5) / count, mix(0.74, 0.96, at)), false);
        }
      }
    }
    tips[n] = current[n] = { x: apex[0], y: apex[1], z: apex[2], n, small: s.small, laid: out.length, until: Infinity };
    apexes.push(current[n]);
  }
  out.tips = tips;
  out.apexes = apexes;
  out.shafts = shafts;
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
  return [PLACE.root.x + d[0] / depth * DRUSE_FOCAL, PLACE.root.u + dot(d, DRUSE_UP) / depth * DRUSE_FOCAL, depth];
}

// 17: the crystal, the day's druse, growing with the day's work (C8), turning under a light that stays (C7). Each weekday
// grows its own from a seed and a silhouette of its own (`druseShafts`), Monday first; Sunday's has no `when` and is
// the group's last, so a scene with no work day yet shows it: Monday leans left, Tuesday is a squat cluster, Wednesday a
// twin, Thursday a wide fan, Friday's largest shaft stands off the root leaning, Saturday is a low comb and Sunday the
// tall spire. Only Sunday's middle shaft stands more than half again over its neighbours.
// `sprout` is the share of its points a form shows with no hours worked: the least that stands its seed about 25 pt
// over the root at every angle of its turn, with a point or two to spare. The low forms grow their shafts together from
// the stone, so their seed is a larger share of them: the comb's is most of it, and it grows from about 27 to 37 pt.
const FORMS = [
  { name: "crystal-1", seed: 12, kind: "lean", sprout: 0.14 },
  { name: "crystal-2", seed: 6, kind: "squat", sprout: 0.32 },
  { name: "crystal-3", seed: 6, kind: "twin", sprout: 0.14 },
  { name: "crystal-4", seed: 3, kind: "fan", sprout: 0.2 },
  { name: "crystal-5", seed: 3, kind: "off", sprout: 0.2 },
  { name: "crystal-6", seed: 3, kind: "comb", sprout: 0.6 },
  { name: "crystal-7", seed: 26, kind: "spire", sprout: 0.14 },
];
// A form's points, grown once for the bake: the crystal, the urgency's glints and the new day's outline read them.
const DRUSE_POINTS = {};
function formPoints(form) {
  if (!DRUSE_POINTS[form.name]) DRUSE_POINTS[form.name] = druse(form.seed, DRUSE_SPACING, form.kind);
  return DRUSE_POINTS[form.name];
}
// A form keeps to where a grown form can reach (`PLACE.crystalBox`) at every angle of its turn, with room for a point's
// own size, so the lantern beside it and the air over it, which the dust rises through, are never crossed: refused at
// the bake, read every 6° on every third point, 2 pt inside the box.
const BOX_MARGIN = 2;
// The share of a form's points the day's hours show (C8's line), from its seed (`sprout`, a seventh for the tall forms)
// to the whole form at six hours: the tall forms' line as it is written here, each other's the same line laid between
// its own seed and the whole, so every form grows on the same hours.
const GROWTH = [[0, 0.14], [1, 0.45], [3, 0.8], [6, 1]];
const growthOf = (form) => GROWTH.map(([w, v]) => [w, form.sprout + (1 - form.sprout) * (v - GROWTH[0][1]) / (1 - GROWTH[0][1])]);
const grownShare = (form, worked) => {
  const line = growthOf(form);
  for (let k = 1; k < line.length; k++) {
    if (worked <= line[k][0]) return mix(line[k - 1][1], line[k][1], (worked - line[k - 1][0]) / (line[k][0] - line[k - 1][0]));
  }
  return 1;
};
function keepsToItsBox(name, points) {
  const box = PLACE.crystalBox;
  for (let a = 0; a < 360; a += 6) {
    for (let k = 0; k < points.length; k += 3) {
      const [x, u] = druseOnCanvas(points[k], a * Math.PI / 180);
      if (x < box.x0 + BOX_MARGIN || x > box.x1 - BOX_MARGIN || u > box.u1 - BOX_MARGIN) {
        throw new Error(`${name}: a point reaches x ${x.toFixed(1)}, u ${u.toFixed(1)} at ${a}° of the turn, outside the crystal's box`);
      }
    }
  }
}
// The faces' light as the cloud lays it: a face turned full to the light stands at `FACE_TOP` of the facets' ramp, a
// weave of their mid and light inks as the moss and the stone are and never a slab of one, at every angle of the turn;
// a face turned from it keeps `FACE_AMBIENT` of that, so the range is narrowed from the top and not only dimmed. Only
// the gloss's flash and the fire's light lift a face over it.
const FACE_TOP = 0.66, FACE_AMBIENT = 0.2;
function drawCrystals(g, S) {
  const r = PLACE.root;
  const motion = DRUSE_MOTION === "turn" ? { turn: { period: TURN_SECONDS } }
    : { sway: { degrees: SWAY_DEGREES, period: SWAY_SECONDS } };
  const camera = g.camera({ eye: DRUSE_EYE, look: [0, 0, 0], fov: DRUSE_FOV, centre: [r.x, HEIGHT - r.u], motion });
  FORMS.forEach((form, n) => {
    const points = formPoints(form);
    keepsToItsBox(form.name, points);
    const cloud = g.cloud(form.name, {
      camera, sizeAt: DRUSE_DISTANCE, unit: 1 / 2048, fog: [DRUSE_DISTANCE - 0.5, 10], light: DRUSE_LIGHT,
      ambient: FACE_AMBIENT, back: 0.4, tone: S.facet, front: { points: FRONT, lift: 0.45, emit: { strength: 1.2, reach: "near" } },
    }, (c) => {
      for (const p of points) {
        c.point(p.x / DRUSE_SCALE, p.y / DRUSE_SCALE, p.z / DRUSE_SCALE,
          { light: p.light * FACE_TOP, normal: p.normal, tone: p.heart ? S.heart : S.facet });
      }
    }).either("crystal");
    if (n < FORMS.length - 1) cloud.when(`in:weekday:${n + 1}:${n + 1}`);
    cloud
      .follows({ what: "points", of: "worked", line: growthOf(form), inertia: 4 })
      .follows({ what: "front", of: "activity", line: [[0, 0], [0.15, 0.25], [1, 1]], inertia: 1 })
      .follows({ what: "gloss", of: { pulse: "commit", seconds: 2 }, line: [[0, 1], [1, 3.5]] })
      .follows({ what: "light", of: "moonlight", line: [[0, 0.45], [1, 1]], inertia: 3 });
  });
}

// 17½: the urgency's glint (C8). At each beat of the urgent lantern two to four tips of the day's druse that face it and
// stand clear of the eye flash to the spark's lightest ink for three ticks, a few others each beat, so the druse
// sparkles with the beat rather than pulsing; the spark's light feeds the near reach, so the faces round each tip step
// toward the lantern's red. A cloud's follows move all of it at once (`gloss`, `light`), so the glints are tone loops
// drawn where the tips stand: one turn long (60 s, a tick a frame) so they turn with the form, one for each weekday and
// band of the day's hours, each band glinting only on tips that stand whole and unoutgrown through all of it.
const GLINT_BANDS = [[6, 24], [3, 6], [2, 3], [1, 2], [0.5, 1]];
const GLINT_TICKS = 24;                                  // the urgent beat: once a second, its peak at each second's start
function drawGlints(g, S) {
  const eye = DRUSE_EYE.map((v) => v * DRUSE_SCALE);
  // The lantern's glass, about the root.
  const lamp = [LANTERN.x - PLACE.root.x, LANTERN.u - 12 - PLACE.root.u, 0];
  const turn = (p, c, s) => [c * p[0] + s * p[2], p[1], -s * p[0] + c * p[2]];
  // The glints' loop is the druse's own motion's, and its angle at a tick is the one `druseOnCanvas` takes. The engine
  // turns a point counter-clockwise seen from above (+x toward +z), the other way to `druseOnCanvas`; a sway swings the
  // eye about the druse by the sine of its phase, which turns the points the other way.
  const LOOP_SECONDS = DRUSE_MOTION === "turn" ? TURN_SECONDS : SWAY_SECONDS;
  const druseAngle = (k) => DRUSE_MOTION === "turn" ? -k / (TURN_SECONDS * 24) * TAU
    : SWAY_DEGREES * Math.sin(TAU * k / (SWAY_SECONDS * 24)) * Math.PI / 180;
  FORMS.forEach((form, day) => {
    const points = formPoints(form), shafts = points.shafts;
    for (const [from, to] of GLINT_BANDS) {
      // The follow nears its share over five inertias and stands a hair under it, so a tip counts as whole only once a
      // fiftieth of the form short of the band's share.
      const low = 0.98 * grownShare(form, from) * points.length, high = grownShare(form, to) * points.length;
      const tips = points.apexes.filter((t) => t.laid <= low && t.until >= high);
      if (!tips.length) continue;
      g.toneLoop(`glint-${day + 1}-${Math.round(from * 10)}`, { seconds: LOOP_SECONDS, every: 1 }, (f, k) => {
        const phase = (k + 1) % GLINT_TICKS;                // ticks 23, 0 and 1 of each beat
        if (phase > 2) return;
        // The loop's last tick is the first beat's lead, so its beats are counted round the loop and the seam is one beat.
        const beat = Math.floor((k + 1) / GLINT_TICKS) % Math.floor(LOOP_SECONDS * 24 / GLINT_TICKS);
        const angle = druseAngle(k), c = Math.cos(angle), s = Math.sin(angle);
        const shown = [];
        for (const t of tips) {
          const at = turn([t.x, t.y, t.z], c, s), axis = turn(shafts[t.n].axis, c, s);
          const toLamp = norm([lamp[0] - at[0], lamp[1] - at[1], lamp[2] - at[2]]);
          const toEye = norm([eye[0] - at[0], eye[1] - at[1], eye[2] - at[2]]);
          if (dot(axis, toLamp) < 0.2 || dot(axis, toEye) < -0.1) continue;
          const [px, pu, pd] = druseOnCanvas({ x: t.x, y: t.y, z: t.z }, angle);
          // Hidden behind another shaft as it stands grown: any of its axis's points nearer the eye within its radius.
          let hidden = false;
          for (let m = 0; m < shafts.length && !hidden; m++) {
            if (m === t.n) continue;
            const sh = shafts[m];
            for (let q = 0; q <= 6 && !hidden; q++) {
              const along = add3(sh.root, sh.axis, (sh.length + sh.tip) * q / 6);
              const [qx, qu, qd] = druseOnCanvas({ x: along[0], y: along[1], z: along[2] }, angle);
              hidden = qd < pd - sh.radius / DRUSE_SCALE && Math.hypot(qx - px, qu - pu) < sh.radius * DRUSE_DISTANCE / qd;
            }
          }
          if (!hidden) shown.push({ x: px, u: pu, key: h2(beat * 7.3 + day, t.n * 3.1 + t.laid * 0.001) });
        }
        shown.sort((a, b) => a.key - b.key);
        const count = 2 + Math.floor(h2(beat, day + 0.5) * 3);
        for (const t of shown.slice(0, count)) {
          // The flash: a point and its four arms at the peak, the point alone the tick before and after.
          const star = phase === 1 ? [[0, 0, 1], [1, 0, 0.8], [-1, 0, 0.8], [0, 1, 0.8], [0, -1, 0.8]] : [[0, 0, 0.9]];
          for (const [dx, du, tone] of star) {
            const i = Math.floor((t.x + dx) / f.cell.width), j = Math.floor((HEIGHT - t.u - du) / f.cell.height);
            if (i >= 0 && j >= 0 && i < f.columns && j < f.rows) f.tone(i, j, { surface: S.spark, tone });
          }
        }
      }).either("glint").when("urgent", `in:weekday:${day + 1}:${day + 1}`, `in:worked:${from}:${to}`);
    }
  });
}

// 20: the dust (C16), fine pale grains rising off the crystal while the agents work: none while no tab works, a few
// while one works in silence, many at an event.
function drawDust(g, S, ink) {
  const r = PLACE.root;
  // Born anywhere from 26 pt over the root to well over the tallest tip (156 pt over it), 60 pt across, at the rule's
  // own size.
  const z = DRUSE_SIZE;
  const column = Math.floor((r.x - 30 * z) / CW), row = Math.floor((HEIGHT - r.u - 156 * z) / CW);
  g.particles({
    name: "dust", count: 60, area: { column, row, columns: Math.round(60 * z / CW), rows: Math.round(130 * z / CW) },
    velocity: [0, -1.6], spread: 0.5, life: 5, fade: [0.3, 0.5], sway: { amount: 1, period: 7 }, mark: "dot",
    ink: ink.facetBright, free: { size: 0.75, sizeSpread: 0.5, add: true },
  }).follows({ param: "count", of: "activity", line: [[0, 0], [0.15, 6], [1, 60]], inertia: 1 });
}

// 21: the new day (C15). The work day turns and the forms' follows stand at once at the new day's seed, so yesterday's
// druse would be gone in a tick; this clip covers that tick. It cannot know which form stood nor how far it had grown,
// so it is one burst in the shape of a grown druse: the one of the seven most like the others (the most of each other's
// outline shared, read at rest), drawn at rest as the cloud draws it, the nearest point a tone cell, in the facets' own
// inks shaded by the gap's light, so for its first half second the crystal stays a crystal. Then it breaks from the tips
// down, each 2-pt cell lifting off as a dot, rising faster as it goes and drifting a little, warming to a pale cream
// gold as the morning catches it (a cool lavender by day, which stands against the sunbeams) and thinning out. As the
// last ones leave a soft light blooms on the stone round the root and the new day's seed glints once. All of it in four
// seconds, kept to the crystal's box across, so it never reaches the lantern beside it.
const NEW_DAY_SECONDS = 4, NEW_DAY_EVERY = 2, NEW_DAY_HOLD = 0.5;
function drawNewDay(g, S) {
  const box = PLACE.crystalBox, root = PLACE.root, light = norm(DRUSE_LIGHT);
  // The 2-pt cells each form covers at rest, and the form that shares the most of the others' outlines.
  const outline = FORMS.map((form) => {
    const seen = new Set();
    for (const p of formPoints(form)) {
      const [x, u] = druseOnCanvas(p, 0);
      seen.add(Math.floor(x / 2) * 4096 + Math.floor(u / 2));
    }
    return seen;
  });
  const alike = outline.map((a, i) => outline.reduce((sum, b, j) => {
    if (i === j) return sum;
    let both = 0;
    for (const key of a) if (b.has(key)) both++;
    return sum + both / (a.size + b.size - both);
  }, 0));
  const shape = FORMS[alike.indexOf(Math.max(...alike))];
  // That form at rest, the nearest point a point of the canvas: its tone as the facets take the gap's light.
  const nearest = new Map();
  for (const p of formPoints(shape)) {
    const [x, u, depth] = druseOnCanvas(p, 0);
    const key = Math.floor(x) * 4096 + Math.floor(u), was = nearest.get(key);
    if (was && was.depth <= depth) continue;
    const lit = p.light * (0.12 + 0.88 * Math.max(0, dot(p.normal, light)));
    nearest.set(key, { depth, surface: p.heart ? S.heart : S.facet, tone: clamp(0.18 + 0.7 * lit, 0, 0.9) });
  }
  let low = Infinity, high = -Infinity;
  const cells = new Map();
  for (const [key, look] of nearest) {
    const px = Math.floor(key / 4096), pu = key - px * 4096, home = Math.floor(px / 2) * 4096 + Math.floor(pu / 2);
    if (!cells.has(home)) cells.set(home, []);
    cells.get(home).push({ x: px + 0.5, u: pu + 0.5, look: { surface: look.surface, tone: look.tone } });
  }
  const homes = [];
  for (const [key, looks] of cells) {
    const ci = Math.floor(key / 4096), cu = key - ci * 4096, x = ci * 2 + 1, u = cu * 2 + 1;
    homes.push({ x, u, ci, cu, looks });
    low = Math.min(low, u); high = Math.max(high, u);
  }
  const dots = homes.map((d) => {
    const a = h2(d.ci + 0.3, d.cu + 7.1), b = h2(d.ci + 5.9, d.cu + 2.3), c = h2(d.ci + 9.4, d.cu + 4.4);
    // The tips leave first, the foot last.
    const delay = NEW_DAY_HOLD + 1.3 * (1 - (d.u - low) / (high - low)) + 0.25 * a;
    return { ...d, delay, life: Math.min(2.2 + 0.6 * b, NEW_DAY_SECONDS - 0.1 - delay), speed: 7 + 7 * c,
      drift: (b - 0.5) * 4, phase: a * TAU, keep: c };
  });
  // Where the seed stands at the root, and its glint's time.
  const seed = { x: root.x + 1, u: root.u + Math.round(11 * DRUSE_SIZE) }, glint = [3.1, 3.6];
  g.toneClip("new-day", { seconds: NEW_DAY_SECONDS, every: NEW_DAY_EVERY }, (f, k) => {
    const t = k * NEW_DAY_EVERY / 24;
    const w = f.cell.width, h = f.cell.height;
    const put = (x, u, look) => {
      const i = Math.floor(x / w), j = Math.floor((HEIGHT - u) / h);
      if (i >= 0 && i < f.columns && j >= 0 && j < f.rows) f.tone(i, j, look);
    };
    // The light blooming on the stone round the root as the last dots leave: sinking dots, thickest at its middle.
    const bloom = smooth(2.5, 3.2, t) * smooth(4, 3.4, t);
    if (bloom > 0.02) {
      eachCellIn(f, root.x - 22, root.x + 22, root.u - 8, root.u + 4, (i, j, x, u) => {
        const top = PLACE.stoneTop(x);
        if (top === null || u > top || u < top - 6) return;
        const cover = clamp(bloom * 0.7 * Math.exp(-Math.pow((x - root.x) / 13, 2)) * smooth(top - 6, top - 1, u), 0, 0.7);
        if (cover > 0.06) f.tone(i, j, { surface: S.dawn, tone: 0.9, coverage: cover });
      });
    }
    for (const d of dots) {
      const age = t - d.delay;
      if (age > d.life) continue;
      if (age <= 0) {
        // Still where the form stood, in the facets' inks.
        for (const c of d.looks) put(c.x, c.u, c.look);
        continue;
      }
      const share = age / d.life;
      // Thinning: each dot drops out at its own share of its life, the last ones near its end.
      if (share > 0.45 + 0.55 * d.keep) continue;
      const u = d.u + d.speed * age + 6 * age * age;
      const x = clamp(d.x + d.drift * age + 1.5 * Math.sin(d.phase + age * 2.4), box.x0 + 2, box.x1 - 4);
      // From the facets' pale up to the morning's ink over the first third of its rise, then paling back as it thins.
      const tone = share < 0.3 ? mix(0.5, 1, share / 0.3) : 1 - 0.4 * (share - 0.3) / 0.7;
      for (const [dx, du] of [[0, 0], [1, 0], [0, 1], [1, 1]]) put(x - 0.5 + dx, u - 0.5 + du, { surface: S.dawn, tone });
    }
    // The seed's one glint: a point and its arms in the facets' lightest ink.
    if (t >= glint[0] && t < glint[1]) {
      const arm = t < glint[0] + 0.15 || t >= glint[1] - 0.15 ? 0 : 2;
      put(seed.x, seed.u, { surface: S.facet, tone: 1 });
      for (let r = 1; r <= arm; r++) {
        for (const [dx, du] of [[r, 0], [-r, 0], [0, r], [0, -r]]) put(seed.x + dx, seed.u + du, { surface: S.facet, tone: 0.9 });
      }
    }
  }).on("newDay");
}
