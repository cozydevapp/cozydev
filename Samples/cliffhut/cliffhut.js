// The cliff hut: a log hut on a ledge of a snowy cliff under the northern lights, a sample scene of letters in
// materials. It is drawn in three layers, as the two reference films are:
//
// - What is solid is written: clouds in characters gathered into one picture, the nearest point in a cell winning.
//   Every cell of a solid is written, on the surface's own dark body, and a surface's brightness is carried by its
//   ink, not by how sparse its letters are. A surface takes its characters from the direction its grain runs on the
//   screen, worked out from the point's own place: the logs' courses and the eaves in lying strokes, the boards and the
//   door in standing ones, the roof's snow in strokes down its fall line, the spruces' boughs in strokes along each
//   bough, the crag's lit faces in strokes down their fall line with a few `! '` among them, its faces in shade in
//   dense dim `: ; \`, and the far fells sparsely, `^` on their crest and `_` on their snow, in colder, fainter inks,
//   so they recede. Form is drawn as lit volumes: the faces the moon (by day the low sun) finds from the upper right
//   are bright, the faces away are dim marks on dark body. The bodies stay dark by day too, darker than the sky, so
//   the light is carried by the letters.
// - What is not solid is a smooth wash or free light with no letters: the aurora's curtains, the mist in the valley,
//   the afterglow over the fells. They stand before the clouds in the stack, so the solids hide them where they stand.
// - What moves over the solids is particles and free marks: the smoke from the chimney and the snow's glitter.
//
// The motif: the hut stands on a ledge of a crag of four buttresses, its gable with the door and the lantern turned to
// the left, its long wall with two windows to the right, toward the moon; a tall spruce stands on the ledge to the
// right of it and two small ones to the left; a ridge of far fells lies behind, low under the hut's roof, with the
// aurora coming down behind it, so the fells and the roof cut its hem. The camera stands across the gulf a little over
// the ridge, swaying slowly.
//
// When the agent asks, the lantern by the door is lit amber, a colour no window has, and its light breathes on the wall
// and the snow round it, in whole cells; when the question is urgent the lantern burns red and beats once a second.
//
// Units on the canvas are its points: x from the canvas's left edge, y down from its top. The canvas is 86 columns by
// 82 rows of 4 × 8 pt in density 1 (344 × 656 pt), anchored at the bottom: a letter of the references' size in a window
// of 960 × 600, and in full screen, where density 1.5 is drawn at a scale of about 1.5, the same again. The strip is
// the canvas's right 240 pt and the core its lower 600. The 104 pt left of the strip lie under the terminal's text in a
// window of 960 × 600 and right of it in a full screen, so nothing solid stands there: what reaches toward the strip's
// left edge dissolves before it. World units are metres: x to the right, y up, z away from the eye.

const TAU = Math.PI * 2;
const CW = 4, CH = 8, COLS = 86, ROWS = 82;
const W = COLS * CW, H = ROWS * CH;
const OFFX = W - 240, OFFY = H - 600;  // the strip's left edge and the core's top, in canvas points
const clamp = (v, a, b) => v < a ? a : v > b ? b : v;
const smooth = (a, b, v) => { const t = clamp((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
const mix = (a, b, t) => a + (b - a) * t;
const h2 = (a, b) => { const x = Math.sin(a * 127.1 + b * 311.7) * 43758.5453; return x - Math.floor(x); };
function vnoise(x, y) {
  const xi = Math.floor(x), yi = Math.floor(y), xf = x - xi, yf = y - yi;
  const u = xf * xf * (3 - 2 * xf), v = yf * yf * (3 - 2 * yf);
  const a = h2(xi, yi), b = h2(xi + 1, yi), c = h2(xi, yi + 1), d = h2(xi + 1, yi + 1);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}
const hex = (rgb) => "#" + rgb.map((c) => clamp(Math.round(c), 0, 255).toString(16).padStart(2, "0")).join("");
const unit = (v) => { const l = Math.hypot(v[0], v[1], v[2]) || 1; return [v[0] / l, v[1] / l, v[2] / l]; };
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const add = (a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
const sc = (a, s) => [a[0] * s, a[1] * s, a[2] * s];

// ---- the characters ------------------------------------------------------------------------------------------------
// A stroke for each direction a grain can run on the screen: lying, rising to the right, standing, falling to the
// right. A surface with a grain takes the one its grain runs in, and a dim point a fainter mark of the same kind.
const STROKE = { h: "-", f: "/", v: "|", b: "\\" };
// The stone's: round lowercase marks, the darkest first, which the bake sorts by how much of the cell each covers.
const STONE_SET = ".:oeas";
// The steps of a colour a surface's light picks among, and the light under which a point takes a dark mark.
const TONES = [0.2, 0.28, 0.38, 0.5, 0.62, 0.76, 0.9, 1.0];
const DARK = 0.1;
const EXTRA = "()'`.,_=~^+*o!;";  // the lantern, the stars, the snow's and the windows' marks
const CHARS = Array.from(new Set(Array.from(Object.values(STROKE).join("") + STONE_SET + EXTRA))).join("");

// ---- the light of the day ------------------------------------------------------------------------------------------
const STOPS = [
  { elevation: -12, side: "both", name: "night" }, { elevation: -4, side: "rising", name: "dawn" },
  { elevation: -4, side: "setting", name: "dusk" }, { elevation: 6, side: "setting", name: "gold" },
  { elevation: 12, side: "both", name: "day" },
];
// A colour at night, at the golden hour and by day; dawn and dusk lie between.
const byStop = (night, gold, day, duskShare = 0.62) => ({
  night, dawn: night.map((v, k) => mix(v, day[k], 0.4)), dusk: night.map((v, k) => mix(v, gold[k], duskShare)), gold, day,
});
const scaled = (c, v) => Object.fromEntries(Object.entries(c).map(([k, x]) => [k, x.map((y) => y * v)]));
// The sky, ink 0: near black at night, a deep violet at dusk, a winter blue by day, darker than the snow.
const SKY = byStop([5, 8, 16], [124, 92, 124], [128, 158, 198], 0.45);
// The letters' inks, each material its own; the brightest a material shows, its light taking it down.
const LOG = byStop([204, 150, 108], [240, 172, 112], [236, 180, 128]);
const BOARD = byStop([184, 136, 100], [222, 156, 104], [220, 166, 120]);
// At dusk the lit letters take most of the afterglow's rose; the faces in shade keep the night's cold (STONE_SHADE).
const SNOW = byStop([206, 220, 255], [255, 190, 172], [255, 255, 255], 0.9);
const SNOW_SHADE = byStop([110, 128, 184], [196, 150, 176], [214, 226, 246]);
const STONE = byStop([140, 152, 188], [255, 150, 128], [214, 218, 228], 0.9);
const STONE_WARM = byStop([156, 150, 168], [248, 160, 130], [222, 214, 208], 0.9);
const STONE_SHADE = byStop([140, 152, 188], [104, 116, 172], [214, 218, 228]);
const NEEDLE = byStop([120, 184, 160], [150, 156, 98], [96, 150, 112]);
const NEEDLE_DARK = byStop([88, 140, 126], [112, 118, 78], [66, 112, 88]);
const FAR = byStop([46, 58, 92], [150, 116, 150], [140, 160, 196]);
const FAR_SNOW = byStop([92, 112, 166], [214, 178, 196], [208, 222, 244]);
const WINDOW = byStop([236, 212, 164], [255, 214, 160], [92, 110, 134]);
const WINDOW_WARM = byStop([255, 232, 190], [255, 226, 180], [112, 130, 152]);
// The bodies: each surface's own dark colour, a silhouette against the sky in every light, by day and at dusk too,
// so the light is carried by the letters on them. The snow's is the lightest of them, the far fells' lies nearest the
// sky's own, as distance gives it. (At dusk a body is 0.45 of the way from its night to its golden hour.)
const LOG_BODY = byStop([30, 20, 18], [21, 11, 14], [46, 30, 24], 0.45);
const SNOW_BODY = byStop([32, 40, 68], [45, 31, 55], [74, 88, 116], 0.45);
const STONE_BODY = byStop([13, 15, 24], [15, 8, 20], [40, 44, 58], 0.45);
const NEEDLE_BODY = byStop([9, 20, 20], [11, 11, 16], [16, 32, 28], 0.45);
// The far fells' body lies only a little off the sky's own in each light, so they recede behind the near snow and stone.
const FAR_BODY = byStop([9, 12, 24], [108, 80, 114], [100, 124, 160], 0.45);
const WINDOW_BODY = byStop([88, 62, 36], [96, 66, 40], [34, 40, 52], 0.45);
const EAVE_BODY = byStop([10, 8, 10], [12, 8, 10], [24, 18, 18], 0.45);
// The light: the aurora's, the mist's, the afterglow's, the smoke's, the glitter's, the stars' and the lantern's.
const AURORA_G = [70, 255, 160], AURORA_T = [60, 220, 200], AURORA_V = [160, 100, 255];
const AFTERGLOW = byStop([0, 0, 0], [170, 92, 66], [60, 66, 70], 0.6);
const MIST = byStop([20, 28, 50], [84, 60, 80], [80, 88, 98], 0.5);
const SMOKE = byStop([20, 26, 40], [30, 28, 40], [14, 17, 22]);
const SPARK = byStop([220, 236, 255], [255, 236, 214], [255, 255, 255]);
const STAR = byStop([196, 210, 255], [120, 96, 120], [0, 0, 0]);
const LAMP = byStop([255, 196, 110], [255, 200, 124], [150, 130, 100]);
// The question's lantern is amber, deeper than any window's cream, so it is told from them at a glance.
const AMBER = byStop([255, 138, 34], [255, 140, 40], [255, 150, 50]);
const AMBER_HEART = byStop([255, 214, 150], [255, 214, 150], [255, 220, 160]);
const LAMP_HEART = byStop([255, 240, 200], [255, 236, 200], [220, 200, 160]);
const URGENT = byStop([255, 72, 44], [255, 78, 50], [255, 86, 60]);
const URGENT_HEART = byStop([255, 176, 110], [255, 180, 120], [255, 190, 130]);

// ---- the camera ----------------------------------------------------------------------------------------------------
// Across the gulf and a little over the hut's ridge, looking down at the ledge, so the roof's snow shows.
const EYE = [-12, 15.2, -50], LOOK = [2.6, 7.3, 0.8], FOV = 27, CENTRE = [OFFX + 158, OFFY + 214];
const MOON = unit([0.6, 0.62, -0.5]);  // the moon by night, the low sun by day: from the upper right, a little before
const FOCAL = H / 2 / Math.tan(FOV / 2 * Math.PI / 180);
const FORWARD = unit(LOOK.map((v, k) => v - EYE[k]));
const RIGHT = unit([FORWARD[2], 0, -FORWARD[0]]);
const UP = [FORWARD[1] * RIGHT[2] - FORWARD[2] * RIGHT[1], FORWARD[2] * RIGHT[0] - FORWARD[0] * RIGHT[2],
  FORWARD[0] * RIGHT[1] - FORWARD[1] * RIGHT[0]];
// Where a point of the world lands on the canvas, in points from its top-left, at the camera as written, as the engine
// sees it; and how far along the view it lies.
function project(p) {
  const v = p.map((c, k) => c - EYE[k]);
  const depth = dot(v, FORWARD);
  return [CENTRE[0] + dot(v, RIGHT) / depth * FOCAL, CENTRE[1] - dot(v, UP) / depth * FOCAL, depth];
}
// Whether a point lands on the canvas with a margin for the sway.
const onCanvas = (p, m = 16) => { const [x, y, d] = project(p); return d > 1 && x > -m && x < W + m && y > -m && y < H + m; };
// The world step that lands `share` of a density-1.5 cell's width apart on the canvas at point p.
const CELL15 = CW / 1.5;
const stepAt = (p, share = 0.7) => share * CELL15 * Math.max(project(p)[2], 1) / FOCAL;
// The stroke a grain from a to b draws on the screen. A cell is twice as tall as wide, so its `/` stands at about 63°:
// the angle is read in the cell's own proportion.
function strokeOf(a, b) {
  const pa = project(a), pb = project(b);
  const dx = pb[0] - pa[0], dy = pb[1] - pa[1];
  let ang = Math.atan2(-dy / 2, dx);
  if (ang < 0) ang += Math.PI;
  const deg = ang * 180 / Math.PI;
  if (deg < 24 || deg > 156) return "h";
  if (deg < 68) return "f";
  if (deg < 112) return "v";
  return "b";
}
// The light a face keeps: `ambient` in the shade, all of it facing the moon.
const lambert = (n, ambient) => ambient + (1 - ambient) * Math.max(0, dot(n, MOON));
const facesEye = (p, n, by = 0.02) => dot(n, unit(EYE.map((e, k) => e - p[k]))) > by;
// What reaches toward the strip's left edge dissolves before it, thinner, so nothing solid lies under the text at
// 960 × 600 and a full screen shows no seam where it ends: whether a point at canvas x is kept, by a hash of where it
// lies, and how much of its light it keeps.
// The hash is a density-1 cell's, so a cell is dropped whole: a cell holds several points, and dropping points one by
// one would leave each cell one and no fray at all.
const cellHash = (x, y) => h2(Math.floor(x / CW) * 0.37 + 0.3, Math.floor(y / CH) * 0.71 + 0.7);
// Toward the strip's left edge the cells thin; the crag's over some eighteen columns, the last ones few and far apart,
// so its rock goes out into the night instead of being cut off.
const edgeShare = (x) => smooth(OFFX + 4, OFFX + 52, x);
const cragEdgeShare = (x) => Math.pow(smooth(OFFX + 4, OFFX + 76, x), 1.6);
const keptAtEdge = (x, y, share = 1) => cellHash(x, y) < edgeShare(x) * share;
// The leftmost a soft wash's centre may stand: its 32 pt dot then ends at the strip's edge.
const EDGE = OFFX + 17;
const edgeLight = (x) => 0.45 + 0.55 * smooth(OFFX + 4, OFFX + 64, x);

// ---- the hut, in its own frame: x across the gable, z along its long walls, y up from the floor ----------------------
const HW = 4.0, HD = 5.0, WALL = 2.4, RIDGE = 2.1, OVER = 0.5, LOGR = 0.17;
const ANGLE = 36 * Math.PI / 180, HUT = [1.6, 6.0, 0.8];
const ca = Math.cos(ANGLE), sa = Math.sin(ANGLE);
const toWorld = (x, y, z) => [HUT[0] + x * ca + z * sa, HUT[1] + y, HUT[2] - x * sa + z * ca];
const turn = (n) => [n[0] * ca + n[2] * sa, n[1], -n[0] * sa + n[2] * ca];
const DOOR = { x0: -0.7, x1: 0.2, y0: 0.3, y1: 1.95 };
const GABLE_WINDOW = { x0: -0.4, x1: 0.4, y0: WALL + 0.3, y1: WALL + 0.95 };
const SIDE_WINDOWS = [{ z0: -1.7, z1: -0.9, y0: 0.95, y1: 1.7 }, { z0: 0.5, z1: 1.3, y0: 0.95, y1: 1.7 }];
const CHIMNEY = { x: 1.0, z: 1.4, half: 0.28, top: WALL + RIDGE + 0.55 };
const LANTERN = [0.62, 1.7, -HD / 2 - 0.18];

function hutPoints() {
  const out = [];
  // A point of the hut: where it lies in the hut's frame, its normal there, the way its grain runs (or none), its
  // material's kind, its ink and its light before the moon's.
  const push = (x, y, z, n, grain, kind, ink, own, emit) => {
    const p = toWorld(x, y, z), nw = turn(n);
    if (!facesEye(p, nw, -0.05) && !emit) return;
    out.push({ p, mat: kind, grain: grain ? turn(grain) : null, ink, light: emit ? own : own * lambert(nw, 0.34), emit: !!emit });
  };
  const S = stepAt(toWorld(0, WALL, 0), 0.6);
  const jit = (a, b) => (h2(a * 0.731 + 0.13, b * 1.371 + 0.71) - 0.5) * S;
  // A log at height y: s from its seam below (−1) through its middle (0) to its seam above (+1).
  const logAt = (y) => {
    const k = Math.floor(y / (2 * LOGR)), yc = (k + 0.5) * 2 * LOGR, s = clamp((y - yc) / LOGR, -1, 1);
    return { s, bulge: LOGR * Math.sqrt(Math.max(0, 1 - s * s)), seam: Math.abs(s) > 0.72, k };
  };
  // The light a log keeps: its round top catches the moon, its seam is dark; along it the wood's grain, slow.
  const logOwn = (L, along) => L.seam ? 0.16 : (0.62 + 0.38 * (1 - Math.abs(L.s - 0.25))) * (0.88 + 0.24 * (vnoise(along * 1.1 + L.k * 5.1, L.k * 0.7) - 0.5));
  // The long wall, facing the right and the shade, with two windows.
  for (let y = 0; y < WALL; y += S * 0.7) for (let z = -HD / 2 - 0.2; z <= HD / 2 + 0.2; z += S) {
    const yy = y + jit(y, z) * 0.4, zz = z + jit(z, y);
    const L = logAt(yy), win = SIDE_WINDOWS.find((w) => zz >= w.z0 && zz <= w.z1 && yy >= w.y0 && yy <= w.y1);
    if (win) {
      const bar = Math.abs(zz - (win.z0 + win.z1) / 2) < 0.04;
      const frame = zz - win.z0 < 0.07 || win.z1 - zz < 0.07 || yy - win.y0 < 0.07 || win.y1 - yy < 0.07;
      if (bar || frame) { push(HW / 2 + 0.04, yy, zz, [1, 0, 0], [0, 1, 0], "board", "board", 0.75); continue; }
      const pane = h2(Math.floor(zz / 0.13) + 31, Math.floor(yy / 0.18));
      push(HW / 2 + 0.01, yy, zz, [1, 0, 0], null, "window", pane > 0.5 ? "windowWarm" : "window", 0.7 + 0.3 * pane, true);
      continue;
    }
    push(HW / 2 + L.bulge, yy, zz, [Math.sqrt(Math.max(0, 1 - L.s * L.s)), L.s, 0], [0, 0, 1], "log", "log", logOwn(L, zz));
  }
  // The gable, facing the left and the moon: logs to the eaves with the door, boards above with the window.
  for (let y = 0; y < WALL + RIDGE; y += S * 0.7) {
    const half = y < WALL ? HW / 2 + 0.2 : (HW / 2) * (1 - (y - WALL) / RIDGE);
    for (let x = -half; x <= half; x += S) {
      const xx = x + jit(x, y), yy = y + jit(y, x) * 0.4;
      if (yy < WALL) {
        if (xx >= DOOR.x0 && xx <= DOOR.x1 && yy >= DOOR.y0 && yy <= DOOR.y1) {
          const edge = xx - DOOR.x0 < 0.07 || DOOR.x1 - xx < 0.07 || DOOR.y1 - yy < 0.07;
          const seam = Math.abs(((xx - DOOR.x0) / 0.18) % 1 - 0.5) > 0.38;
          push(xx, yy, -HD / 2 - 0.06, [0, 0, -1], [0, 1, 0], "board", "board", edge ? 0.35 : seam ? 0.45 : 0.85);
          continue;
        }
        const L = logAt(yy);
        push(xx, yy, -HD / 2 - L.bulge, [0, L.s, -Math.sqrt(Math.max(0, 1 - L.s * L.s))], [1, 0, 0], "log", "log", logOwn(L, xx));
      } else {
        if (xx >= GABLE_WINDOW.x0 && xx <= GABLE_WINDOW.x1 && yy >= GABLE_WINDOW.y0 && yy <= GABLE_WINDOW.y1) {
          const bar = Math.abs(xx) < 0.04 || Math.abs(yy - (GABLE_WINDOW.y0 + GABLE_WINDOW.y1) / 2) < 0.04;
          const pane = h2(Math.floor(xx / 0.13) + 7, Math.floor(yy / 0.18));
          if (bar) push(xx, yy, -HD / 2 - 0.02, [0, 0, -1], [0, 1, 0], "board", "board", 0.6);
          else push(xx, yy, -HD / 2 - 0.02, [0, 0, -1], null, "window", pane > 0.5 ? "windowWarm" : "window", 0.75 + 0.25 * pane, true);
          continue;
        }
        const seam = Math.abs(((xx + 5) / 0.2) % 1 - 0.5) > 0.36;
        push(xx, yy, -HD / 2, [0, 0, -1], [0, 1, 0], "board", "board", seam ? 0.4 : 0.85);
      }
    }
  }
  // The log ends at the gable's right corner, standing out past the long wall: round ends, a ring of shade.
  for (let k = 0; k < Math.floor(WALL / (2 * LOGR)); k++) {
    const yc = (k + 0.5) * 2 * LOGR;
    for (let a = 0; a < TAU; a += 0.3) for (let r = 0; r <= LOGR; r += S * 0.5) {
      push(HW / 2 + 0.2 + Math.cos(a) * r * 0.3, yc + Math.sin(a) * r, -HD / 2 - 0.2, [0.2, 0, -1], null, "end", "log",
        r > LOGR * 0.7 ? 0.35 : 0.95);
    }
  }
  // The roof: two slopes under a thick snow from the eaves to the ridge and past both gables; the snow's lip along the
  // gable's edge, the barge board under it, and the eaves' dark underside.
  const run = HW / 2 + OVER, SNOWD = 0.32;
  for (const side of [-1, 1]) {
    const slopeN = unit([side * (RIDGE + 0.12), run, 0]);
    const down = unit([side * run, -(RIDGE + 0.12), 0]);  // the fall line, in the hut's frame
    const slopeLen = Math.hypot(run, RIDGE + 0.12);
    for (let q = 0; q <= 1; q += S * 0.8 / slopeLen) for (let z = -HD / 2 - OVER; z <= HD / 2 + OVER; z += S) {
      const zz = z + jit(z, q * 50);
      const x = side * run * (1 - q), y = WALL - 0.12 + (RIDGE + 0.12) * q;
      const ch = CHIMNEY;
      if (side > 0 && Math.abs(x - ch.x) < ch.half + 0.05 && Math.abs(zz - ch.z) < ch.half + 0.05) continue;
      // The snow's surface rolls a little across the slope, so its strokes are not all one brightness.
      const roll = 0.9 + 0.2 * (vnoise(zz * 1.6, q * 4 + side) - 0.5) + 0.12 * (vnoise(zz * 4.1 + q * 9, side * 3) - 0.5);
      push(x + slopeN[0] * SNOWD, y + slopeN[1] * SNOWD, zz, slopeN, down, "roof", "snow", 1.15 * roll);
    }
    // The snow's thick lip along the gable's front edge and the barge board under it, seen from the front.
    for (let q = 0; q <= 1.02; q += S * 0.6 / slopeLen) for (let t = -0.12; t <= SNOWD + 0.04; t += S * 0.5) {
      const x = side * run * (1 - q), y = WALL - 0.12 + (RIDGE + 0.12) * q;
      const board = t < 0.02;
      push(x + slopeN[0] * Math.max(t, 0), y + slopeN[1] * Math.max(t, 0) + Math.min(t, 0), -HD / 2 - OVER - 0.03,
        [side * 0.15, 0.35, -1], board ? null : [down[0], down[1], 0], board ? "eave" : "lip", board ? "board" : "snow",
        board ? 0.4 : 0.98);
    }
    // The snow's edge over the eaves, seen from the right, and the eaves' dark underside under it.
    if (side > 0) for (let z = -HD / 2 - OVER; z <= HD / 2 + OVER; z += S) {
      for (let t = 0; t <= SNOWD; t += S * 0.5) {
        push(run + 0.04, WALL - 0.12 + t - 0.05 * vnoise(z * 3, 1), z + jit(z, t * 40), [1, 0.25, 0], [0, 0, 1], "lip", "snow", 0.9);
      }
      for (let u = 0; u <= OVER; u += S * 0.6) push(HW / 2 + u, WALL - 0.14 - 0.02 * u, z, [0.2, -1, 0], null, "eave", "board", 0.2);
    }
  }
  // The chimney: stone in courses, on the right slope, with a cap of snow.
  const ch = CHIMNEY;
  for (let y = WALL + 0.6; y <= ch.top; y += S * 0.7) for (let u = -ch.half; u <= ch.half; u += S) {
    const course = Math.abs(((y / 0.16) % 1) - 0.5) > 0.38;
    push(ch.x + ch.half, y, ch.z + u, [1, 0, 0], [0, 0, 1], "board", "stone", course ? 0.3 : 0.9);
    push(ch.x + u, y, ch.z - ch.half, [0, 0, -1], [1, 0, 0], "board", "stone", course ? 0.3 : 0.95);
  }
  for (let u = -ch.half - 0.06; u <= ch.half + 0.06; u += S) for (let v = -ch.half - 0.06; v <= ch.half + 0.06; v += S) {
    push(ch.x + u, ch.top + 0.08, ch.z + v, [0, 1, 0], null, "snow", "snow", 0.95);
  }
  // Snow banked against the foot of both walls, but not before the door.
  for (let t = 0; t < 1; t += S / 6) {
    for (let w = 0; w <= 0.6; w += S * 0.7) {
      const hgt = 0.42 * (1 - w / 0.6) * (0.7 + 0.3 * vnoise(t * 9, 2));
      const z = -HD / 2 - 0.25 + (HD + 0.5) * t;
      push(HW / 2 + 0.15 + w, hgt, z, unit([0.5, 1, 0]), null, "snow", "snow", 0.75 + 0.4 * h2(z * 9.1, w * 7.3));
      // Before the door the bank is trodden down to its sill.
      const x = -HW / 2 - 0.25 + (HW + 0.5) * t;
      const trodden = x > DOOR.x0 - 0.15 && x < DOOR.x1 + 0.15;
      push(x, trodden ? Math.min(hgt, DOOR.y0) : hgt, -HD / 2 - 0.15 - w, unit([0, 1, -0.5]), null, "snow", "snow", 0.75 + 0.4 * h2(x * 9.1, w * 7.3));
    }
  }
  return out;
}

// ---- the cliff: a promontory of great rounded blocks under the hut, stepping down toward the eye ---------------------
// Each block is a rounded box (a superellipsoid), three metres or more across, so it is many cells and reads as a stone
// and not as noise; its points lie on its whole surface that faces the eye, and the gather keeps the nearest, so a
// block hides what is behind it. Its lit faces are bright, its underside and the cracks against its neighbours dark.
// Their tops carry snow, and the top slab is the ledge the hut stands on. Left of the promontory is the gulf.
const BLOCKS = [
  // centre, half-sizes, a turn about the vertical in radians
  { c: [2.6, 4.85, 1.4], h: [4.9, 1.15, 3.8], yaw: 0.05 },   // the ledge under the hut
];
const BLOCK_POWER = 2.3;  // how square a block is: 2 a sphere, higher a box with rounded edges
// Down the cliff the stone sinks into the dark of the gulf: the share of its light kept at height y.
const depthLight = (y) => 0.62 + 0.38 * smooth(-9, 3, y);
const LEDGE_TOP = BLOCKS[0].c[1] + BLOCKS[0].h[1];
function blockPoints(b, k) {
  const out = [];
  const [a, bb, c] = b.h, n = BLOCK_POWER;
  const cy = Math.cos(b.yaw), sy = Math.sin(b.yaw);
  const spacing = stepAt(b.c, 0.55);
  const area = 4 * (a * bb + bb * c + c * a) * 1.15;
  const N = Math.round(area / (spacing * spacing));
  const golden = Math.PI * (3 - Math.sqrt(5));
  for (let i = 0; i < N; i++) {
    // A direction from the block's middle, spread evenly over the sphere, and where the surface lies along it.
    const y = 1 - 2 * (i + 0.5) / N, r = Math.sqrt(1 - y * y), t = golden * i;
    const d = [Math.cos(t) * r, y, Math.sin(t) * r];
    const s = Math.pow(Math.pow(Math.abs(d[0] / a), n) + Math.pow(Math.abs(d[1] / bb), n) + Math.pow(Math.abs(d[2] / c), n), -1 / n);
    const lp = [d[0] * s, d[1] * s, d[2] * s];
    const g = lp.map((v, m) => Math.sign(v) * Math.pow(Math.abs(v / b.h[m]), n - 1) / b.h[m]);
    // Weathered: the surface dented a little, slowly over it.
    const dent = 1 - 0.06 * vnoise(lp[0] * 1.2 + k * 7, lp[1] * 1.5 + lp[2] * 0.9);
    const local = lp.map((v) => v * dent);
    const p = [b.c[0] + local[0] * cy + local[2] * sy, b.c[1] + local[1], b.c[2] - local[0] * sy + local[2] * cy];
    const nrm = unit([g[0] * cy + g[2] * sy, g[1], -g[0] * sy + g[2] * cy]);
    if (!facesEye(p, nrm, -0.1)) continue;
    if (!onCanvas(p)) continue;
    // Snow on what turns up, its edge ragged: the ledge under the hut wherever it faces up, a lower block's top in
    // patches.
    const patchy = k === 0 ? 0.5 : 0.62 + 0.3 * h2(k, 41);
    const snowy = nrm[1] > patchy + 0.3 * (vnoise(p[0] * 1.1 + k, p[2] * 1.3) - 0.5);
    if (snowy) {
      const tex = 0.86 + 0.18 * (vnoise(p[0] * 2.1, p[2] * 2.1) - 0.5) + 0.16 * (vnoise(p[0] * 5.3 + p[2] * 2, p[2] * 5.3) - 0.5);
      out.push({ p: [p[0], p[1] + 0.06, p[2]], mat: "snow", ink: "snow",
        light: tex * (0.7 + 0.45 * h2(p[0] * 9.3, p[2] * 11.1 + k)) * lambert(unit([nrm[0] * 0.4, 1, nrm[2] * 0.4]), 0.55) * depthLight(p[1]) });
      continue;
    }
    // The stone: lit by the moon, its grain slow so a cell keeps its letter; darker low on a block, where the one under
    // it shades it, and darkest round its lower edge, the crack against its neighbour.
    const grain = 0.86 + 0.24 * (vnoise(p[0] * 1.8 + k * 3, p[1] * 2.6) - 0.5) + 0.2 * (vnoise(p[0] * 4.2 + p[2] * 3, p[1] * 5.5 + k) - 0.5);
    const low = 0.45 + 0.55 * smooth(-0.95, 0.1, local[1] / b.h[1]);
    // A third of each cell's light is its own, so a lit face mixes its marks and never runs in a row of one.
    const own = 0.72 + 0.5 * h2(p[0] * 13.1 + k, p[1] * 7.7 + p[2] * 3.3);
    // The stone's grain runs down its face: the fall line, the world's down laid into the surface.
    const fall = add([0, -1, 0], sc(nrm, nrm[1]));
    const litFace = lambert(nrm, 0) > 0.22;
    out.push({ p, mat: litFace ? "stone" : "shade", grain: litFace && Math.hypot(...fall) > 0.2 ? fall : null, ink: h2(Math.floor(p[0] / 1.3), Math.floor(p[1] / 0.9) + k) > 0.6 ? "stoneWarm" : "stone",
      light: 1.7 * Math.pow(lambert(nrm, 0.1), 1.3) * grain * low * own * depthLight(p[1]) });
  }
  return out;
}
// The crag under the ledge: one face of rock leaning back as it rises, falling from the ledge's front to below the
// frame and reaching further left as it falls, so it fills the strip's lower half. Buttresses stand out of it in
// vertical ribs, their left sides to the moon and their right sides in shade, with gullies between; three ragged
// ledges cross it, where the snow lies. The face is a height field, z over x and y: each point is seen once.
const cragLeft = (y) => -1.4 + 0.5 * (y - 3.7) - 1.4 * vnoise(y / 2.2, 9);
const LEDGES = [-0.2, -5.4, -11];
// A buttress's height out of the face, 0 in a gully to 1 on its crest: four or so across the strip, each rising
// over a short steep face in shade and falling over a broad one turned to the moon on the right, leaning a little as they fall.
function ribAt(x, y) {
  const u = x / 4.6 + 0.5 * vnoise(x * 0.18, y * 0.12) + 0.04 * y, s = u - Math.floor(u);
  return s < 0.32 ? smooth(0, 1, s / 0.32) : smooth(0, 1, (1 - s) / 0.68);
}
function cragZ(x, y) {
  const rib = ribAt(x, y);
  let z = -2.4 + 0.3 * (y - 3.7) - 2.8 * rib - 0.4 * vnoise(x * 0.9, y * 0.7);
  for (const [k, yl] of LEDGES.entries()) {
    const at = yl + 1.2 * (vnoise(x * 0.35, k * 4) - 0.5);
    z += 1.7 * smooth(at, at + 0.45, y);
  }
  return z;
}
function cragPoints() {
  const out = [];
  for (let y = 3.75; y > -16; ) {
    const step = stepAt([4, y, cragZ(4, y)], 0.6);
    for (let x = cragLeft(y); x < 16; x += step) {
      const xx = x + (h2(x * 3.1, y * 1.7) - 0.5) * step, yy = y + (h2(y * 2.3, x * 1.9) - 0.5) * step * 0.6;
      const z = cragZ(xx, yy), p = [xx, yy, z];
      if (!onCanvas(p)) continue;
      const e = 0.04, fx = (cragZ(xx + e, yy) - cragZ(xx - e, yy)) / (2 * e), fy = (cragZ(xx, yy + e) - cragZ(xx, yy - e)) / (2 * e);
      const nrm = unit([fx, fy, -1]);
      // Snow where the face turns up: the ledges' tops, ragged at their edges.
      if (nrm[1] > 0.72 + 0.2 * (vnoise(xx * 1.3, yy * 1.1) - 0.5)) {
        const tex = 0.86 + 0.18 * (vnoise(xx * 2.1, z * 2.1) - 0.5);
        out.push({ p: [xx, yy + 0.05, z], mat: "snow", ink: "snow", fray: xx - cragLeft(yy),
          light: tex * (0.75 + 0.4 * h2(xx * 9.3, yy * 11.1)) * lambert(unit([nrm[0] * 0.4, 1, nrm[2] * 0.4]), 0.55) * depthLight(yy) });
        continue;
      }
      // The stone: the moon on it, a gully's depth and the ledge over it shading it, and each cell a share of its own.
      const rib = ribAt(xx, yy);
      const under = LEDGES.reduce((m, yl) => Math.min(m, 0.55 + 0.45 * smooth(0, 1.4, yl - yy) + (yy > yl ? 1 : 0)), 1);
      const grain = 0.86 + 0.24 * (vnoise(xx * 1.6, yy * 2.4) - 0.5) + 0.2 * (vnoise(xx * 4.2 + z, yy * 5.5) - 0.5);
      const own = 0.72 + 0.5 * h2(xx * 13.1, yy * 7.7 + z * 3.3);
      const fall = add([0, -1, 0], sc(nrm, nrm[1]));
      const light = 2.1 * Math.pow(lambert(nrm, 0.08), 1.5) * (0.5 + 0.45 * rib) * Math.min(under, 1) * grain * own * depthLight(yy);
      // A face the moon does not find is written in its own dense, dim marks; a lit one in strokes down its fall line.
      const lit = lambert(nrm, 0) > 0.22;
      const warm = h2(Math.floor(xx / 1.3), Math.floor(yy / 0.9)) > 0.6 ? "stoneWarm" : "stone";
      if (!lit) {
        out.push({ p, mat: "shade", grain: null, ink: "stoneShade", light: clamp(0.2 + 0.35 * light, 0.18, 0.36), fray: xx - cragLeft(yy) });
        continue;
      }
      // A buttress's crest catches the light along its top, a brighter standing line; across its lit face run bedding
      // joints every metre and a half or so, lying marks, so each reads as a rib of rock with a top and a foot.
      const crest = rib > 0.9;
      const bed = 1.5 + 0.4 * h2(Math.floor(xx / 4.6), 3), jy = yy + 0.6 * vnoise(xx * 0.3, 7);
      const joint = !crest && jy - bed * Math.floor(jy / bed) < 0.24;
      out.push({ p, mat: "stone", grain: crest ? [0, -1, 0] : joint ? [1, 0, 0] : Math.hypot(...fall) > 0.2 ? fall : null,
        at: crest || joint ? 0 : undefined, ink: warm, fray: xx - cragLeft(yy),
        light: crest ? clamp(Math.max(light, 0.32) * 1.5, 0.7, 1) : joint ? Math.max(light, 0.32) * 0.85 : Math.max(light, 0.32) });
    }
    y -= stepAt([4, y, cragZ(4, y)], 0.6) * 0.8;
  }
  return out;
}
function cliffPoints() {
  return blockPoints(BLOCKS[0], 0).concat(cragPoints());
}

// ---- the spruces: tiers of drooping boughs, points on their outer shell, snow on their upper sides --------------------
// A point's stroke is the bough's own direction on the screen, from the trunk out and down, so a bough on the left is
// `/` and one on the right `\`.
function sprucePoints(base, height, radius, share, seed) {
  const out = [];
  const spacing = stepAt(base, share);
  const TIERS = Math.max(6, Math.round(height / 0.42));
  for (let k = 0; k < TIERS; k++) {
    const f = k / (TIERS - 1), y0 = base[1] + 0.35 + f * (height - 0.6);
    const R = radius * Math.pow(1 - f, 0.95) + 0.08, droop = 0.34 * (1 - f) + 0.1;
    const boughs = Math.round(7 + 5 * (1 - f)), phase = h2(k, seed) * TAU;
    for (let q = 0.15; q <= 1; q += spacing / Math.max(R, 0.2)) {
      for (let a = 0; a < TAU; a += spacing / Math.max(0.05, R * q)) {
        const lobe = Math.pow(0.5 + 0.5 * Math.cos(boughs * (a - phase)), 1.5);
        const r = R * q * (0.78 + 0.28 * lobe), y = y0 + 0.3 - droop * q * q - 0.12 * q * q * lobe;
        const p = [base[0] + Math.cos(a) * r, y, base[2] + Math.sin(a) * r];
        if (!onCanvas(p)) continue;
        const nrm = unit([Math.cos(a), 0.55 - 0.3 * q, Math.sin(a)]);
        if (!facesEye(p, nrm, -0.35)) continue;
        // The bough's direction there: out from the trunk and down along its droop.
        const along = unit([Math.cos(a), -2 * droop * q / Math.max(R, 0.2) - 0.15, Math.sin(a)]);
        const bough = Math.round(boughs * (a - phase) / TAU);
        const top = q > 0.45 && vnoise(a * boughs / 2.2 + k * 3.7, q * 3 + seed) > 0.56;
        // The bough's tip and its upper side are lit; under the tier above, and inside, it is in shade.
        const under = k < TIERS - 1 ? 0.5 + 0.5 * smooth(0.45, 0.95, q) : 1;
        const own = (0.5 + 0.5 * q) * under * (0.85 + 0.3 * (h2(bough + 17 * k, seed) - 0.5));
        if (top) out.push({ p: [p[0], p[1] + 0.04, p[2]], mat: "needle", grain: along, ink: "snow",
          light: own * lambert(unit([0.2 * Math.cos(a), 1, 0.2 * Math.sin(a)]), 0.45) });
        else out.push({ p, mat: "needle", grain: along, ink: h2(bough + 17 * k, seed) > 0.45 ? "needle" : "needleDark",
          light: own * lambert(nrm, 0.3) });
      }
    }
  }
  return out;
}

// ---- the far plane: a ridge of fells across the gulf, low under the hut's roof, snow on their tops --------------------
const FAR_Z = 150;
// The fells' crest: a long ridge with two tops at the left; its small tops are steep enough that the aurora's hem,
// coming down behind it, is cut by a jagged line.
// Nothing in it shorter than some five metres, six cells at that distance, so the crest rises and falls in rounded
// swells instead of stepping and notching from cell to cell.
const ridge = (x) => -9.5 + 7 * vnoise(x / 16, 1) + 6 * vnoise(x / 6, 2) + 2.6 * vnoise(x / 3.6, 3);
function farPoints() {
  const out = [];
  const step = stepAt([0, 0, FAR_Z], 0.6);
  for (let x = -60; x <= 70; x += step) {
    const xx = x + (h2(x * 3, 1) - 0.5) * step;
    const top = ridge(xx), slope = (ridge(xx + 0.5) - ridge(xx - 0.5)) / 1.0;
    for (let below = 0; below < 30; below += step * 1.6) {
      // The crest itself is not jittered, so no lone cell stands up out of it as a notch.
      const yy = top - below + (below > 0 ? (h2(below * 2, xx) - 0.5) * step : 0);
      // The slope falls toward the eye as it goes down; gullies run down it.
      const z = FAR_Z + 8 * vnoise(xx / 10, 4) - 1.2 * below;
      const p = [xx, yy, z];
      if (!onCanvas(p, 8)) continue;
      const [px, py] = project(p);
      if (!keptAtEdge(px, py)) continue;
      const gully = vnoise(xx / 2.0 + yy / 5, yy / 3.5);
      const nrm = unit([-slope * 1.2 + (gully - 0.5) * 0.7, 0.6, -0.8]);
      const snowy = below < 1.4 + 2.4 * vnoise(xx / 3, 5) || (gully > 0.74 && below < 10);
      // The flank's grain runs down its fall line: up the crest to the right reads `/`, down it `\`.
      const fade = 1 - 0.5 * smooth(2, 20, below);
      // Far off, the fells take their own sparse marks: `^` on the crest, `_` on the snow below it, and dim specks on
      // the bare rock, in cold, faint inks, so they recede from the crag's strokes.
      // The crest's own row of `^` stands on the sky's ground, not the fells' body, so the silhouette's edge is letters
      // and does not step from cell to cell as a row of blocks.
      out.push({ p, mat: below < 0.9 ? "farCrest" : "far", at: below < 0.9 ? 0 : 1, ink: snowy ? "farSnow" : "far",
        light: snowy ? 0.8 * lambert(nrm, 0.35) * fade * edgeLight(px) : 0.06 + 0.03 * gully });
    }
  }
  return out;
}

// What each cloud holds, made once, so the glitter can find the snow it lies on.
let MADE = null;
function made() {
  if (MADE) return MADE;
  // The crag's own left edge frays too: over its last metre and a half (six to ten cells) its cells thin and dim.
  const keep = (list) => list.filter((q) => {
    const [x, y] = project(q.p);
    if (q.fray === undefined) return keptAtEdge(x, y);
    // The crag's rock: what is left near the edge dims as it thins, so its last cells go out instead of ending lit.
    q.light *= (0.4 + 0.6 * smooth(OFFX + 4, OFFX + 76, x)) * (0.45 + 0.55 * smooth(0, 1.5, q.fray));
    return cellHash(x, y) < cragEdgeShare(x) * Math.pow(smooth(0, 1.5, q.fray), 0.7);
  });
  const cliff = keep(cliffPoints().concat(
    sprucePoints([7.6, LEDGE_TOP - 0.05, 4.4], 4.8, 1.3, 0.5, 13),
    sprucePoints([-1.7, LEDGE_TOP - 0.05, 3.2], 2.6, 0.8, 0.5, 21)));
  MADE = { far: farPoints(), cliff, hut: hutPoints(), near: keep(sprucePoints([-1.4, 0, -19], 7.2, 1.45, 0.55, 9)) };
  return MADE;
}

function generate() {
  const g = cozy.glyphs({
    name: "cliffhut", title: "Cliff hut", author: "cozydev", version: "0.2.0", license: "MIT",
    canvas: { columns: COLS, rows: ROWS, anchor: "bottom", cell: [CW, CH], densities: [1, 1.5] },
    chars: CHARS,
  });
  g.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);
  g.stops(STOPS.map((s) => ({ elevation: s.elevation, side: s.side, light: "#ffffff" })));
  // The near reach for the windows and the lantern, which lies on the logs and the snow about them; the wide one for
  // the question.
  g.glow({ near: { reach: 10, gain: 2.4 }, wide: { reach: 44, gain: 4 }, haze: 0.12 });

  // ---- the inks, every one made before anything is drawn, in one order, so each density's file holds the same ----
  const ink = (c) => g.ink(STOPS.map((s) => hex(c[s.name])));
  const skyInk = ink(SKY);  // ink 0: the sky
  // Each colour in TONES steps, the darkest first: a point's light picks its step, so a surface's brightness is
  // carried by its ink and not by how much of the cell its mark covers.
  const families = {
    log: LOG, board: BOARD, snow: SNOW, stone: STONE, stoneWarm: STONE_WARM, stoneShade: STONE_SHADE, needle: NEEDLE, needleDark: NEEDLE_DARK,
    far: FAR, farSnow: FAR_SNOW, window: WINDOW, windowWarm: WINDOW_WARM,
  };
  const inks = Object.fromEntries(Object.entries(families).map(([k, c]) => [k, TONES.map((v) => ink(scaled(c, v)))]));
  const bodies = {
    log: ink(LOG_BODY), snow: ink(SNOW_BODY), stone: ink(STONE_BODY), needle: ink(NEEDLE_BODY), far: ink(FAR_BODY),
    window: ink(WINDOW_BODY), eave: ink(EAVE_BODY), sky: skyInk,
  };
  const auroraInks = [];
  for (const colour of [AURORA_G, AURORA_T, AURORA_V]) {
    auroraInks.push([0.1, 0.17, 0.26, 0.36].map((v) => ink({
      night: colour.map((c) => c * v), dawn: colour.map((c) => c * v * 0.3), dusk: colour.map((c) => c * v * 0.45),
      gold: [0, 0, 0], day: [0, 0, 0],
    })));
  }
  const auroraWash = ink({ night: [10, 44, 32], dawn: [3, 12, 9], dusk: [5, 18, 14], gold: [0, 0, 0], day: [0, 0, 0] });
  const glowInk = ink(AFTERGLOW), mistInk = ink(MIST);
  const smokeInk = ink(SMOKE), sparkInk = ink(SPARK), starInk = ink(STAR), dimStarInk = ink(scaled(STAR, 0.55));
  const amberInk = ink(AMBER), amberHeart = ink(AMBER_HEART);
  const lampInk = ink(LAMP), lampHeart = ink(LAMP_HEART), postInk = ink(scaled(LOG, 0.55));
  const urgentInk = ink(URGENT), urgentHeart = ink(URGENT_HEART);
  const cw = g.cell.width, ch = g.cell.height;

  // ---- the materials: one stroke a direction for each surface with a grain, the stone's lowercase, each on its body --
  // A material is its dark marks and its lit ones: a point in the dark takes one of the first, any other one of the
  // second, picked by a hash of where it lies, so a face never runs in a row of one letter. Its ink carries its
  // brightness (`dim` 1), and its light is only the place in the ramp of the mark it takes.
  // `rare`: the share of lit points that take one of the lit marks after the first, the rest taking the first.
  const M = (dark, lit, ground, rare) => {
    const m = g.material({ among: dark + lit, gain: 1, dim: 1, ground });
    return { m, dark: dark.length, lit: lit.length, n: dark.length + lit.length, rare };
  };
  const strokes = (dark, ground, extra = "", rare) =>
    Object.fromEntries(Object.entries(STROKE).map(([k, c]) => [k, M(dark, c + extra, ground, rare)]));
  const materials = { log: strokes(".", bodies.log), board: strokes(".", bodies.log), roof: strokes(".", bodies.snow),
    lip: strokes(".", bodies.snow), needle: strokes(".", bodies.needle) };
  materials.far = M(".", "^_", bodies.far);
  materials.farCrest = M(".", "^", bodies.sky);
  materials.window = M("-", "=", bodies.window);
  materials.snow = M(".", "-,'", bodies.snow, 0.22);
  materials.stone = strokes(":", bodies.stone, "!'", 0.22);
  materials.shade = M(".", ":;\\", bodies.stone);
  materials.eave = M(".", "_", bodies.eave);
  materials.end = M(".", "o", bodies.log);

  // ---- the stars, in whole cells, over the strip ----
  g.still("stars", (f) => {
    for (let j = 0; j < g.row(320); j++) for (let i = g.column(OFFX + 2); i < g.columns; i++) {
      const x = g.x(i), y = g.y(j);
      if (h2(Math.floor(x / 4) * 0.37, Math.floor(y / 8) * 0.71) < 0.986) continue;
      f.put(i, j, { mark: "char", char: h2(x, y) > 0.8 ? "+" : h2(x, y) > 0.4 ? "." : "'", ink: h2(y, x) > 0.5 ? starInk : dimStarInk });
    }
  }).when("dark");

  // The crest of the far fells and the hut's ridge on the canvas, which the aurora's hem comes down behind.
  const crestY = project([0, ridge(0), FAR_Z])[1];

  // ---- the aurora: before the clouds in the stack, so the solids hide it where they stand ----
  // A soft wash of green along the hem, and two slow curtains of long standing strokes over it, each a ray of lenses
  // stacked up from a hem that waves: brightest at the hem and fading up, green at the hem, teal over it and violet at
  // the top; a wave of light travels along each. Over the text only a trace.
  const AUR = 30, AUR_EVERY = 3;
  g.freeLoop("aurora", { seconds: AUR, every: AUR_EVERY }, (f, k, t) => {
    const ph = TAU * t / AUR;
    const curtains = [
      // The near curtain's hem dips behind the fells' crest and the hut's roof, so they cut it.
      { base: crestY + 14, amp: 24, len: 70, off: 0, gain: 1, rays: 5, step: 3.4 },
      { base: crestY - 70, amp: 20, len: 52, off: 2.1, gain: 0.7, rays: 3, step: 4.2 },
    ];
    curtains.forEach((c, ci) => {
      for (let xi = 0; xi < W / c.step; xi++) {
        const x = 1 + xi * c.step + 1.4 * (h2(xi, ci) - 0.5);
        const hem = c.base + c.amp * Math.sin(x / c.len + c.off + 0.4 * Math.sin(ph + x / 110)) + 6 * Math.sin(x / 19 + ph * 2 + ci);
        const wave = 0.45 + 0.55 * Math.pow(0.5 + 0.5 * Math.sin(x / 31 - ph * 3 + c.off), 1.5);
        const shimmer = 0.65 + 0.35 * vnoise(x / 7 + 3 * Math.cos(ph), 3 * Math.sin(ph) + ci * 5);
        // Nothing of it lies left of the strip, where the text is.
        if (x < OFFX + 2) continue;
        const over = smooth(OFFX + 2, OFFX + 60, x);
        const b = wave * shimmer * c.gain * (0.1 + 0.9 * over);
        if (b < 0.1) continue;
        // The wash: a soft glow along the hem, every fourth ray.
        if (xi % 4 === 0 && x >= EDGE) {
          const a = Math.round(clamp(0.5 * b, 0, 1) * 15) / 15;
          if (a >= 1 / 15) f.mark(x, hem - 18, { mark: "dot", size: 32, weight: 7, ink: auroraWash, alpha: a, add: true });
        }
        for (let s = 0; s < c.rays; s++) {
          // A ray's height and its lenses' spacing wander along the curtain, so its top is ragged and its rows do not
          // line up from ray to ray.
          const tall = 0.5 + 0.5 * vnoise(x / 13 + ci * 4, 2 + Math.sin(ph) * 0.6);
          if (s >= Math.round(c.rays * tall + 0.4)) break;
          const size = 18 + 10 * h2(xi, s + ci);
          const y = hem - s * (15 + 8 * h2(xi, ci + 11)) - 8 + 9 * (h2(xi, s + 3) - 0.5);
          const level = Math.round(clamp(b * (1.15 - 0.2 * s), 0, 1) * 3.5);
          const set = s < 2 ? auroraInks[0] : s < 4 ? auroraInks[1] : auroraInks[2];
          const alpha = Math.round(clamp(0.7 * b * (1 - 0.13 * s), 0, 1) * 15) / 15;
          if (alpha < 1 / 15) continue;
          f.mark(x, y, { mark: "lens", angle: Math.PI / 2, size, weight: 0, ink: set[clamp(level, 0, 3)], alpha, add: true });
        }
      }
    });
  }).when("dark");

  // ---- the afterglow: the sky's light low over the fells, warm at dusk and pale by day, a band of large soft lights
  // before the clouds in the stack, so the fells, the cliff and the hut stand against it ----
  g.freeStill("afterglow", (f) => {
    for (let k = 0; k < 4; k++) for (let x = EDGE + 11 * (k % 2); x < W + 16; x += 22) {
      const y = crestY + 10 - 22 * k + 14 * (vnoise(x / 40, k * 3) - 0.5);
      const a = Math.round(clamp([0.55, 0.42, 0.26, 0.12][k] * (0.75 + 0.5 * vnoise(x / 60, 7 + k))
        * smooth(EDGE, EDGE + 50, x), 0, 1) * 15) / 15;
      if (a < 1 / 15) continue;
      f.mark(x, y, { mark: "dot", size: 32, weight: 7, ink: glowInk, alpha: a, add: true });
    }
  }).when("!dark");

  // ---- the mist in the valley: a smooth wash under the fells, before the clouds, so the cliff stands before it ----
  g.freeStill("mist", (f) => {
    for (let k = 0; k < 3; k++) for (let x = EDGE + 13 * k; x < W + 16; x += 26) {
      const y = crestY + 46 + 20 * k + 12 * (vnoise(x / 30, k * 5) - 0.5);
      const a = Math.round(clamp([0.5, 0.4, 0.3][k] * (0.7 + 0.6 * vnoise(x / 50, 3 + k))
        * smooth(EDGE, EDGE + 50, x), 0, 1) * 15) / 15;
      if (a < 1 / 15) continue;
      f.mark(x, y, { mark: "dot", size: 32, weight: 7, ink: mistInk, alpha: a, add: true });
    }
  });

  // ---- the solids: one picture of letters, four clouds on one camera ----
  const camera = g.camera({ eye: EYE, look: LOOK, fov: FOV, centre: CENTRE, motion: { sway: { degrees: 1.2, period: 48 } } });
  // The light is worked out here, per point, so the clouds take no light of their own.
  const look = { camera, unit: 1 / 1024, sizeAt: 40, ambient: 1 };
  const write = (c, list) => {
    for (const q of list) {
      // A point's stroke: its grain's direction on the screen, or a lying one without a grain.
      const m = materials[q.mat];
      const mat = m.h ? m[q.grain ? strokeOf(q.p, add(q.p, sc(unit(q.grain), 0.2))) : "h"] : m;
      const light = clamp(q.light, 0, 1), step = clamp(Math.round(light * (TONES.length - 1)), 0, TONES.length - 1);
      const pick = h2(q.p[0] * 17.3 + q.p[2] * 5.1, q.p[1] * 23.7);
      const rare = mat.rare === undefined ? 1 : mat.rare;
      const index = light < DARK ? Math.floor(pick * mat.dark)
        : q.at !== undefined ? mat.dark + q.at : mat.dark + (pick < rare ? Math.floor(pick / rare * mat.lit) : 0);
      c.point(q.p[0], q.p[1], q.p[2], { ink: inks[q.ink][step], light: (index + 0.5) / mat.n, size: 1, chars: mat.m,
        emit: q.emit || undefined });
    }
  };
  const all = made();
  g.cloud("far", Object.assign({}, look, { unit: 1 / 128, fog: [300, 400], chars: materials.far.m }), (c) => write(c, all.far));
  g.cloud("cliff", Object.assign({}, look, { fog: [120, 60], chars: materials.shade.m }), (c) => write(c, all.cliff));
  // The windows shine only when the day is gone; by day their panes are dark glass among the logs, with no halo.
  g.cloud("hut", Object.assign({}, look, { fog: [120, 60], chars: materials.log.h.m }), (c) => {
    write(c, all.hut.map((q) => Object.assign({}, q, { emit: false })));
  });
  g.cloud("windows", Object.assign({}, look, { fog: [120, 60], chars: materials.window.m }), (c) => {
    write(c, all.hut.filter((q) => q.emit));
  }).when("!day").emits({ strength: 0.45, reach: "near" });
  g.cloud("near", Object.assign({}, look, { fog: [120, 60], chars: materials.needle.v.m }), (c) => write(c, all.near));

  // ---- the mist at the crag's foot: a smooth wash over the written, thickening toward the frame's bottom, so the
  // crag sinks into the valley's air and the strip's lower edge is soft ----
  g.freeStill("low-mist", (f) => {
    for (let k = 0; k < 4; k++) for (let x = EDGE + 12 * (k % 2); x < W + 16; x += 24) {
      const y = H - 14 - 30 * k + 12 * (vnoise(x / 34, k * 7) - 0.5);
      const a = Math.round(clamp([0.55, 0.42, 0.28, 0.14][k] * (0.7 + 0.6 * vnoise(x / 46, 11 + k))
        * smooth(EDGE, EDGE + 40, x), 0, 1) * 15) / 15;
      if (a < 1 / 15) continue;
      f.mark(x, y, { mark: "dot", size: 32, weight: 7, ink: mistInk, alpha: a, add: true });
    }
  });

  // ---- the veil at the crag's left edge: soft marks in the sky's own colour laid over its last cells, thickest at the
  // strip's edge, so the fraying rock fades into the sky by tone instead of ending in lone dark cells on a pale day ----
  g.freeStill("edge-veil", (f) => {
    for (let k = 0; k < 3; k++) for (let y = 250 + 10 * k; y < H + 16; y += 22) {
      const x = EDGE + 14 * k + 6 * (vnoise(y / 30, k * 5) - 0.5);
      const a = Math.round(clamp([0.8, 0.55, 0.3][k] * (0.85 + 0.3 * vnoise(y / 40, 9 + k)), 0, 1) * 15) / 15;
      f.mark(x, y, { mark: "dot", size: 32, weight: 7, ink: skyInk, alpha: a });
    }
  });

  // ---- the lantern by the door: unlit by day, lit at night, bright when the agent asks, beating red when urgent ----
  const [lx, ly] = project(toWorld(LANTERN[0], LANTERN[1], LANTERN[2]));
  const li = g.column(lx), lj = g.row(ly);
  // A halo of light cells round the lantern, falling as a Gaussian to nothing inside its square; `reach` in points.
  const halo = (f, inkN, strength, reach) => {
    const Rx = Math.ceil(reach / cw), Ry = Math.ceil(reach / ch);
    for (let dy = -Ry; dy <= Ry; dy++) for (let dx = -Rx; dx <= Rx; dx++) {
      if (Math.abs(dx) <= 1 && Math.abs(dy) <= 1) continue;
      const d = Math.hypot(dx * cw, dy * ch);
      const s = Math.round(strength * Math.exp(-((2.3 * d / reach) ** 2)) * 40) / 40;
      if (s >= 0.025) f.light(li + dx, lj + dy, { ink: inkN, strength: s });
    }
  };
  // The lantern, three cells by three: its cap, its glass with the flame in the middle, its foot. `glass` lights the
  // cap and the foot too, so the whole of it shines when the agent asks.
  const drawLantern = (lit, inkN, heart, glass) => (f) => {
    const all = lit && glass;
    for (const [dx, dy, c] of [[-1, -1, "."], [0, -1, "^"], [1, -1, "."], [-1, 0, "("], [1, 0, ")"], [-1, 1, "'"], [0, 1, "="], [1, 1, "'"]]) {
      const side = dy === 0;
      f.put(li + dx, lj + dy, { mark: "char", char: c, ink: lit && (side || all) ? inkN : postInk, emit: lit && (side || all) });
    }
    f.put(li, lj, { mark: "char", char: "o", ink: lit ? heart : postInk, emit: lit });
  };
  g.still("lantern", drawLantern(false)).when("!dark", "!asking");
  g.still("lantern-lit", drawLantern(true, lampInk, lampHeart)).when("dark", "!asking").emits({ strength: 1.2, reach: "near" });
  g.still("lantern-asking", (f) => { halo(f, amberInk, 0.38, 46); drawLantern(true, amberInk, amberHeart, true)(f); })
    .when("asking", "!urgent").emits({ strength: 2.6, reach: "wide" });
  g.loop("lantern-breath", { seconds: 4, every: 2 }, (f, k, t) => {
    const breath = 0.5 - 0.5 * Math.cos(TAU * t / 4);
    halo(f, amberInk, 0.15 + 0.3 * breath, 30 + 14 * breath);
  }).when("asking", "!urgent");
  g.loop("lantern-urgent", { seconds: 1, every: 2 }, (f, k, t) => {
    const beat = 0.5 - 0.5 * Math.cos(TAU * t);
    halo(f, urgentInk, 0.74 + 0.22 * beat, 66 + 14 * beat);
    drawLantern(true, urgentInk, urgentHeart, true)(f);
  }).when("urgent").emits({ strength: 3, reach: "wide" });

  // ---- the smoke from the chimney: a dim, cool, see-through column rising over it and leaning off to the right, away
  // from the text. A grain that leaves its field comes back at the other end, so the field is a tall column over the
  // mouth, taller than a grain rises in its life, and the grains are born all up it: a small field at the mouth kept
  // them all there, a bright knot that read as a lamp. ----
  const [sx, sy] = project(toWorld(CHIMNEY.x, CHIMNEY.top + 0.1, CHIMNEY.z));
  const smokeRows = 16, smokeRow = Math.max(0, Math.floor(sy / CH) - smokeRows);
  g.particles({ name: "smoke", count: 20, area: { column: Math.floor(sx / CW) - 1, row: smokeRow, columns: 7, rows: Math.floor(sy / CH) - 1 - smokeRow },
    velocity: [0.6, -1.8], spread: 0.4, life: 8, fade: [0.4, 0.5], sway: { amount: 1.5, period: 9 }, mark: "dot", ink: smokeInk,
    free: { size: 10, sizeSpread: 0.5, add: true, weight: 7 } });

  // ---- the snow's glitter: points on the snow that catch the light and go out again, over the written ----
  // Only the cliff's snow, which lies about where the camera looks, so the sway leaves a glint where it lies.
  const snowy = all.cliff.filter((q) => q.mat === "snow" && q.light > 0.5);
  const spots = snowy.filter((q, i) => h2(i * 0.37, 77) > 0.996).map((q) => project(q.p));
  const GL = 6;
  g.freeLoop("glitter", { seconds: GL, every: 2 }, (f, k, t) => {
    spots.forEach(([x, y], i) => {
      const life = (t / GL + h2(i, 9)) % 1;
      if (life > 0.2) return;
      const a = Math.round(Math.sin(Math.PI * life / 0.2) * 15) / 15;
      if (a < 1 / 15) return;
      f.mark(x, y, { mark: "dot", size: 1.4, weight: 4, ink: sparkInk, alpha: a, add: true });
    });
  });

  return g.doc();
}
