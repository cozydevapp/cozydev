// Vision B, "Banvaktsstugan": a small railway halt on an open heath, in the window's right strip. A lineman's
// cottage of ochre boards with a tiled roof stands on a low platform of planks; a semaphore signal with its lamp at
// the platform's end, a telegraph pole and a handcar on the track. One stands beside the track at a man's height:
// the horizon is low and the sky is most of the window. Left of the strip the track bends away toward the horizon
// with its telegraph poles, paler pole by pole, before low far hills.
// x counts from the window's RIGHT edge, negative leftward; y is up from the horizon row. Every plate is drawn in
// those coordinates (`area`).

const SKY_STOPS = [
  {elevation: -90, top: "#060a12", middle: "#0d1724", horizon: "#182a3c"},
  {elevation: -18, top: "#080e1a", middle: "#121f30", horizon: "#20364a"},
  {elevation: -12, top: "#0f1b2e", middle: "#22354a", horizon: "#4a5262"},
  {elevation: -6, top: "#1c3350", middle: "#55586a", horizon: "#b4664a"},
  {elevation: -3, top: "#2a4868", middle: "#8c6c66", horizon: "#de7e42"},
  {elevation: 0, top: "#3a6088", middle: "#bf8c66", horizon: "#fba54a"},
  {elevation: 3, top: "#4c7aa6", middle: "#d8b48c", horizon: "#ffc572"},
  {elevation: 8, top: "#5c92c0", middle: "#b9d0d6", horizon: "#f8dcb0"},
  {elevation: 15, top: "#64a0cf", middle: "#a6cbe0", horizon: "#f0dcbc"},
  {elevation: 30, top: "#62a2d6", middle: "#9bc8e4", horizon: "#ecd9bc"},
  {elevation: 90, top: "#5ea0d8", middle: "#93c4e4", horizon: "#e8d6bc"},
];
const sky = makeSky(SKY_STOPS, 1.35);

const HORIZON = 0.24;
// The platform's top where he walks, in rows from the horizon: a standing man's cap just reaches the horizon.
const S = -20;
// The heath's edge toward the text: from the horizon down to a full screen's lower edge.
const EDGE = landEdge([-256, 4], [-392, -244], 26, 84, 0.42);
const CAB = -110;        // the cottage's middle
const PX = -226;         // the signal's post
const POLE = {x: -18, foot: -28, h: 140};
// The track: level across the strip (its middle row TRACK, the far rail 5 over it and the near rail 5 under), then
// bending away to its vanishing point on the horizon.
const TRACK = -40;
const BEND = [[-262, TRACK], [-350, TRACK], [-440, -24], [-505, -1]];

// A thin line as level runs of whole pixels: y = f(x), rounded, for the columns x0 to x1, `th` rows thick.
function runs(c, x0, x1, f, th, ink, sc) {
  let a = x0, ya = Math.round(f(x0 + 0.5));
  for (let x = x0 + 1; x <= x1; x++) {
    const y = x < x1 ? Math.round(f(x + 0.5)) : null;
    if (y !== ya) {
      c.box(a, ya, x, ya + th, ink, sc);
      a = x;
      ya = y;
    }
  }
}
// y by x through points whose x falls steadily.
function curveFn(pts) {
  return (x) => {
    if (x >= pts[0][0]) return pts[0][1];
    for (let i = 1; i < pts.length; i++) {
      if (x >= pts[i][0]) {
        const a = pts[i - 1], b = pts[i], f = (x - a[0]) / (b[0] - a[0] || 1);
        return a[1] + (b[1] - a[1]) * f;
      }
    }
    return pts[pts.length - 1][1];
  };
}
// A clump of heather: a low bush with a toothed top over a deep foot, its right in shade, its upper left in bloom.
// I: {body, lit, shade, deep, fleck}.
function heather(c, x, y, rx, ry, I, seed) {
  const r = rng(seed);
  const dome = (cx, cy, w, h) => {
    const teeth = Math.max(3, Math.min(26, Math.round(w / 2.1))), n = 2 * teeth, pts = [[cx - w, cy]];
    for (let j = 1; j < n; j++) {
      const f = -1 + 2 * j / n, up = h * Math.sqrt(1 - f * f);
      pts.push([cx + w * f, cy + (j % 2 ? up + 1 + 1.6 * r() : up * 0.84)]);
    }
    pts.push([cx + w, cy]);
    return pts;
  };
  c.ellipse(x + rx * 0.05, y - 0.5, rx * 1.03, Math.max(1, ry * 0.26), I.deep);
  const body = dome(x, y, rx, ry);
  c.poly(body, I.body);
  const sh = clipPolygon(body, 0, x + rx * 0.3, 1);
  if (sh.length >= 3) c.poly(sh, I.shade);
  c.poly(dome(x - rx * 0.24, y + ry * 0.36, rx * 0.56, ry * 0.6), I.lit);
  const n = Math.min(5, Math.round(rx / 4));
  for (let q = 0; q < n; q++) {
    const f = -0.6 + 1.2 * (q + r()) / n, fx = Math.round(x + rx * f), fy = Math.round(y + ry * (0.15 + 0.5 * r()) * Math.sqrt(1 - f * f));
    c.box(fx, fy, fx + 1, fy + 1, f < 0.2 ? I.fleck : I.lit);
  }
}
// A rank of far hills: its body from the crest down to `base`, solid, and under that `shells` layers that follow
// the hill's own line, each with smaller dots, down to `floor`: no level foot shows. scrOf(level) is its screen.
// Nothing is drawn where the body would be thinner than a pixel, so no tip is left half covered, and a layer of
// dots only where it is a pixel and a half thick: under a hill's middle, never in a long row.
function hills(c, x0, x1, step, crest, base, floor, shells, inks, scrOf) {
  const line = (x, k) => base(x) + (floor(x) - base(x)) * k / shells;
  const band = (top, bot, lap, ink, sc, least) => {
    let run = [];
    const flush = () => {
      if (run.length >= 2) c.poly([...run.map((x) => [x, top(x) + lap]), ...run.map((x) => [x, bot(x)]).reverse()], ink, sc);
      run = [];
    };
    for (let x = x0; x <= x1 + 0.01; x += step) {
      if (top(x) - bot(x) >= least) run.push(x); else flush();
      if (run.length >= 28) { const last = run[run.length - 1]; flush(); run = [last]; }
    }
    flush();
  };
  band(crest, base, 0, inks[0], scrOf(1), 1);
  for (let k = 1; k <= shells; k++) band((x) => line(x, k - 1), (x) => line(x, k), 0.5, inks[Math.min(inks.length - 1, k)], scrOf(1 - (k - 0.25) / (shells + 0.5)), 1.5);
}

function generate(input) {
  const t = cozy.theme({name: "banvakten", title: "Banvaktsstugan", author: "sketch", version: "0.0.1", license: "MIT", horizon: HORIZON, unit: 16.5});
  t.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);
  const {ink, key, pale, mix, scale, tone, nightInk} = sky;
  const smooth = sky.smoothstep;
  const inside = (x, y, margin) => edgeOut(EDGE, x, y) < -(margin || 0);
  // A plate over the box x0..x1, y0..y1 of the scene, drawn in the scene's own coordinates.
  const area = (name, palette, x0, y0, x1, y1) => {
    const s = stand(t, name, palette, x1 - x0, y1 - y0, -x0, y1);
    return {c: s.c, p: s.p, item: (more) => s.item(name, 0, 0, more)};
  };

  // ---- inks ----
  // The far hills: five humps, each paler than the one before it, and a wooded rise before them.
  const HUMPS = [[-70, 120, 15, 0.60], [-222, 100, 21, 0.62], [-352, 84, 19, 0.72], [-456, 64, 14, 0.82], [-534, 46, 9, 0.90]];
  const F0 = inkSet(t, sky, "far0", HUMPS.map((h, k) => ["h" + k, ink([0.30, 0.38, 0.56], 0.74, h[3])]));
  const F1 = inkSet(t, sky, "far1", [["t0", ink([0.26, 0.38, 0.36], 0.75, 0.46)], ["t1", ink([0.26, 0.38, 0.36], 0.75, 0.56)]]);

  // The track going away, its poles and their wires: every tone a step further into the haze.
  const BALLAST = [[0.74, 0.70, 0.66], [0.58, 0.55, 0.56], [0.40, 0.38, 0.46]];
  const SLEEPER = [[0.46, 0.33, 0.27], [0.30, 0.21, 0.21], [0.20, 0.15, 0.19]];
  const RAIL = [[0.84, 0.86, 0.90], [0.27, 0.21, 0.24]];
  const WOOD = [[0.58, 0.43, 0.33], [0.36, 0.26, 0.23], [0.23, 0.17, 0.20]];
  const WIRE = [0.20, 0.18, 0.25];
  const POLE_U = [0.15, 0.5, 0.7, 0.82, 0.9, 0.945];
  const POLE_HAZE = [0.48, 0.60, 0.70, 0.79, 0.86, 0.92];
  const awayDefs = [];
  for (let k = 0; k < 10; k++) awayDefs.push(["a" + k, ink(BALLAST[1], 0.82, 0.02 + 0.9 * Math.pow(k / 9, 0.8))]);
  for (let k = 0; k < 4; k++) awayDefs.push(["r" + k, ink(RAIL[1], 0.82, 0.05 + 0.24 * k)]);
  for (let k = 0; k < 4; k++) awayDefs.push(["s" + k, ink(SLEEPER[1], 0.82, 0.05 + 0.2 * k)]);
  for (let k = 0; k < POLE_U.length; k++) awayDefs.push(["p" + k, ink(WOOD[1], 0.74, POLE_HAZE[k])]);
  for (let k = 0; k < 4; k++) awayDefs.push(["w" + k, ink(WIRE, 0.6, 0.06 + 0.1 * k)]);
  awayDefs.push(["railTop", pale(RAIL[0], 0.82, 0.05, 1.3)]);
  const A = inkSet(t, sky, "away", awayDefs);

  // The heath: seven mounds from the far plain to the near heather, each with a lit crest.
  const MOUNDS = 7;
  const groundDefs = [];
  for (let j = 0; j < MOUNDS; j++) {
    const f = j / (MOUNDS - 1);
    const base = mixc([0.58, 0.55, 0.38], [0.20, 0.25, 0.20], Math.pow(f, 0.8));
    const haze = 0.42 * (1 - f) * (1 - f) * (1 - f);
    groundDefs.push(["m" + j, ink(base, 0.86, haze)]);
    groundDefs.push(["c" + j, ink(mixc(base, [0.84, 0.76, 0.42], 0.45), 0.86, haze * 0.8)]);
  }
  groundDefs.push(
    ["heather", ink([0.58, 0.30, 0.56], 0.9, 0.03)], ["heatherLit", ink([0.82, 0.48, 0.72], 0.9, 0.03)], ["heatherShade", ink([0.40, 0.22, 0.44], 0.9, 0.03)],
    ["heatherDeep", ink([0.22, 0.17, 0.28], 0.9, 0.03)], ["fleck", ink([0.96, 0.72, 0.84], 0.9, 0.03)],
    ["heatherFar", ink([0.62, 0.40, 0.58], 0.82, 0.34)], ["heatherMid", ink([0.60, 0.34, 0.56], 0.84, 0.14)],
    ["straw", ink([0.80, 0.72, 0.44], 0.9, 0.04)], ["strawLit", ink([0.95, 0.88, 0.58], 0.9, 0.04)], ["grass", ink([0.36, 0.50, 0.27], 0.9, 0.04)],
    ["stone", ink([0.56, 0.57, 0.62], 0.9, 0.05)], ["stoneShade", ink([0.34, 0.35, 0.47], 0.9, 0.05)], ["stoneLit", ink([0.78, 0.78, 0.76], 0.9, 0.05)],
    ["moss", ink([0.52, 0.56, 0.30], 0.9, 0.04)], ["mossLit", ink([0.80, 0.78, 0.40], 0.9, 0.04)],
    ["path", ink([0.74, 0.64, 0.46], 0.9, 0.08)], ["pathShade", ink([0.44, 0.38, 0.32], 0.9, 0.06)],
  );
  const Gr = inkSet(t, sky, "ground", groundDefs);

  // The track across the strip and the platform of planks.
  const PLANK = [[0.84, 0.72, 0.52], [0.42, 0.32, 0.30]];
  const trackDefs = [
    ["ballast", ink(BALLAST[1], 0.84, 0.02)], ["ballastLit", ink(BALLAST[0], 0.84, 0.02)], ["ballastShade", ink(BALLAST[2], 0.84, 0.02)],
    ["sleeper", ink(SLEEPER[1], 0.84, 0.02)], ["sleeperLit", ink(SLEEPER[0], 0.84, 0.02)], ["sleeperDark", ink(SLEEPER[2], 0.84, 0.02)],
    ["end", ink([0.62, 0.48, 0.36], 0.9, 0.02)],
    ["railTop", pale(RAIL[0], 0.84, 0.03, 1.3)], ["railWeb", ink(RAIL[1], 0.84, 0.02)],
    ["face", ink([0.30, 0.22, 0.24], 0.82, 0.02)], ["post", ink([0.50, 0.38, 0.32], 0.82, 0.02)], ["lip", ink([0.92, 0.80, 0.58], 0.82, 0.02)],
    ["joint", ink([0.50, 0.39, 0.33], 0.82, 0.02)], ["key", key(0.84)],
    ["mile", pale([0.95, 0.94, 0.90], 0.86, 0.04, 1.3)], ["mileShade", pale([0.70, 0.71, 0.76], 0.86, 0.04, 1.3)], ["mileCap", ink([0.18, 0.17, 0.26], 0.86, 0.03)],
  ];
  for (let q = 0; q < 6; q++) trackDefs.push(["k" + q, ink(mixc(PLANK[0], PLANK[1], 0.62 * q / 5), 0.82, 0.02)]);
  const Tk = inkSet(t, sky, "track", trackDefs);

  // The cottage: ochre boards toned from lit to shade, white trim, a green door.
  const OCHRE = [[0.95, 0.74, 0.34], [0.62, 0.40, 0.28]], WHITE = [0.96, 0.94, 0.88];
  const houseDefs = [];
  for (let q = 0; q < 8; q++) houseDefs.push(["w" + q, ink(mixc(OCHRE[0], OCHRE[1], q / 7), 0.74, 0.03)]);
  houseDefs.push(
    ["wallShadow", ink(scale(OCHRE[1], 0.78), 0.74, 0.03)], ["batten", ink(scale(OCHRE[1], 0.9), 0.74, 0.03)],
    ["white", pale(WHITE, 0.74, 0.03, 1.5)], ["whiteShade", pale(mixc(scale(WHITE, 0.74), INK.indigo, 0.12), 0.74, 0.03, 1.5)],
    ["door", ink([0.15, 0.40, 0.32], 0.76, 0.03)], ["doorDark", ink([0.09, 0.26, 0.26], 0.76, 0.03)],
    ["glass", (e) => scale(tone(INK.indigo, e), 0.5 * sky.dark(e))], ["glassLit", (e) => scale(tone(mixc(INK.indigo, INK.blue, 0.4), e), 0.72 * sky.dark(e))],
    ["brass", (e) => nightInk(mixc(INK.orange, INK.yellow, 0.55), e)],
    ["plinth", ink([0.40, 0.36, 0.40], 0.78, 0.03)], ["signInk", ink([0.16, 0.16, 0.24], 0.72, 0.03)],
    ["bench", ink([0.20, 0.42, 0.34], 0.78, 0.03)], ["benchLit", ink([0.40, 0.62, 0.44], 0.78, 0.03)], ["benchDark", ink([0.11, 0.24, 0.26], 0.78, 0.03)],
    ["leaf", ink([0.30, 0.52, 0.26], 0.76, 0.03)], ["bloom", ink([0.92, 0.26, 0.24], 0.76, 0.03)],
    ["churn", ink([0.62, 0.66, 0.72], 0.8, 0.03)], ["churnLit", ink([0.86, 0.88, 0.90], 0.8, 0.03)], ["churnShade", ink([0.36, 0.38, 0.50], 0.8, 0.03)],
    ["barrel", ink([0.56, 0.40, 0.30], 0.78, 0.03)], ["barrelShade", ink([0.34, 0.24, 0.24], 0.78, 0.03)], ["hoop", ink([0.20, 0.19, 0.27], 0.78, 0.03)],
    ["key", key(0.74)],
  );
  const C = inkSet(t, sky, "house", houseDefs);
  const TILE = [[0.88, 0.44, 0.28], [0.50, 0.21, 0.22]];
  const roofDefs = [];
  for (let q = 0; q < 6; q++) roofDefs.push(["s" + q, ink(mixc(TILE[0], TILE[1], q / 5), 0.68, 0.03)]);
  roofDefs.push(
    ["course", ink(scale(TILE[1], 0.8), 0.68, 0.03)], ["tileLit", ink([0.96, 0.58, 0.36], 0.68, 0.03)],
    ["eave", ink([0.26, 0.18, 0.20], 0.7, 0.03)], ["board", ink([0.52, 0.36, 0.30], 0.7, 0.03)],
    ["white", pale(WHITE, 0.68, 0.03, 1.5)], ["whiteShade", pale(mixc(scale(WHITE, 0.74), INK.indigo, 0.12), 0.68, 0.03, 1.5)],
    ["brick", ink([0.70, 0.36, 0.28], 0.64, 0.03)], ["brickShade", ink([0.44, 0.23, 0.25], 0.64, 0.03)], ["brickLit", ink([0.86, 0.50, 0.36], 0.64, 0.03)],
    ["cap", ink([0.24, 0.22, 0.30], 0.64, 0.03)], ["key", key(0.68)],
  );
  const Rf = inkSet(t, sky, "roof", roofDefs);

  // Iron and painted wood: the signal, the telegraph pole, the handcar, the birds.
  const RED = [0.86, 0.20, 0.18];
  const I = inkSet(t, sky, "iron", [
    ["post", pale([0.93, 0.92, 0.86], 0.7, 0.03, 1.4)], ["postShade", pale([0.68, 0.69, 0.74], 0.7, 0.03, 1.4)],
    ["iron", ink([0.15, 0.16, 0.24], 0.7, 0.02)], ["ironLit", ink([0.42, 0.45, 0.56], 0.7, 0.02)],
    ["red", ink(RED, 0.66, 0.02)], ["redShade", ink(scale(RED, 0.64), 0.66, 0.02)], ["band", pale(WHITE, 0.66, 0.02, 1.5)],
    ["glass", (e) => scale(tone(INK.indigo, e), 0.5 * sky.dark(e))], ["glassLit", (e) => scale(tone(mixc(INK.indigo, INK.blue, 0.4), e), 0.72 * sky.dark(e))],
    ["brass", (e) => nightInk(mixc(INK.orange, INK.yellow, 0.55), e)],
    ["pole", ink(WOOD[1], 0.62, 0.03)], ["poleLit", ink(WOOD[0], 0.62, 0.03)], ["poleDark", ink(WOOD[2], 0.62, 0.03)],
    ["insul", pale([0.90, 0.94, 0.92], 0.6, 0.02, 1.5)], ["wire", ink(WIRE, 0.6, 0.04)],
    ["car", ink([0.60, 0.44, 0.30], 0.86, 0.02)], ["carLit", ink([0.86, 0.70, 0.46], 0.86, 0.02)], ["carDark", ink([0.32, 0.23, 0.23], 0.86, 0.02)],
    ["wheel", ink([0.17, 0.17, 0.25], 0.86, 0.02)], ["wheelLit", ink([0.50, 0.52, 0.62], 0.86, 0.02)],
    ["bird", ink([0.13, 0.13, 0.20], 0.58, 0.02)], ["birdPale", pale([0.93, 0.93, 0.90], 0.58, 0.02, 1.4)], ["birdGrey", ink([0.46, 0.48, 0.56], 0.58, 0.02)],
    ["key", key(0.7)], ["keyLow", key(0.86)],
  ]);

  // ---- the far hills, low on the horizon: each hump paler toward the text, its lower half thinning out ----
  const back = [];
  {
    // Behind the strip a hill stands solid down to the heath; left of the land's edge its lower half thins out
    // along its own line.
    const open = (x) => smooth(-250, -330, x);
    const dots = (level) => (level >= 1 ? undefined : cozy.screen(3, 45, level));
    const far = area("hill0", "far0", -600, 0, 0, 30);
    for (let k = HUMPS.length - 1; k >= 0; k--) {
      const [cx, w, h] = HUMPS[k];
      const crest = (x) => 2 + h * Math.pow(Math.max(0, Math.cos((x - cx) / w * Math.PI / 2)), 1.5) * (1 + 0.07 * Math.sin(x / 9 + k)) + 0.5;
      hills(far.c, Math.max(-600, cx - w), Math.min(0, cx + w), 5, crest, (x) => 2 + open(x) * 0.5 * (crest(x) - 2), (x) => 2 + open(x) * 0.26 * (crest(x) - 2), 2, [F0["h" + k]], dots);
    }
    back.push(far.item());

    // The rise: a low line of far wood that slopes down to the plain a little way in under the text.
    const near = area("hill1", "far1", -350, 0, 0, 20);
    const r = rng(23), teeth = [];
    for (let k = 0; k < 140; k++) teeth.push(1 + 3.4 * r());
    const swell = (x) => 2 + (1.5 + 8 * Math.pow(Math.max(0, Math.sin(x / 74 + 2.2)), 1.2) * (0.7 + 0.3 * Math.sin(x / 190)) + 1.2 * Math.sin(x / 27 + 1)) * smooth(-340, -262, x);
    const crest1 = (x) => { const q = Math.floor(-x / 4); return swell(x) + (q % 2 ? teeth[q % 140] : 0.3 * teeth[q % 140]) * smooth(-340, -290, x); };
    hills(near.c, -344, 0, 4, crest1, (x) => 2 + open(x) * 0.5 * (swell(x) - 2), (x) => 2 + open(x) * 0.26 * (swell(x) - 2), 2, [F1.t0, F1.t1], dots);
    back.push(near.item());
  }

  // ---- the heath ----
  const LINE_Y = [3.5, -8, -52, -72, -100, -140, -190], AMP = [1, 1.5, 2.5, 6, 9, 12, 13], LEN = [90, 70, 84, 96, 120, 150, 180];
  const BOTTOM = [-16, -64, -88, -124, -166, -216, -244];
  const lines = [];
  const ground = area("ground", "ground", -520, -244, 0, 8);
  {
    const c = ground.c;
    for (let j = 0; j < MOUNDS; j++) {
      lines.push({y: LINE_Y[j], amp: AMP[j], len: LEN[j], seed: 70 + j, ink: Gr["m" + j], crest: j < 2 ? null : Gr["c" + j], rim: 1.6 + 0.5 * j, lens: 16 + 5 * j, lenses: 8,
        fade: EDGE, keep: (x) => inside(x, LINE_Y[j], 40), bottom: BOTTOM[j]});
    }
    mounds(c, -520, 0, -244, lines);
    const r = rng(8);
    // Heather far off on the plain, flat patches.
    for (let q = 0; q < 16; q++) {
      const x = -250 + 250 * (q + r()) / 16, y = 1 - 14 * r();
      if (!inside(x, y, 30)) continue;
      c.ellipse(x, y, 7 + 9 * r(), 1.2 + 0.8 * r(), y > -6 ? Gr.heatherFar : Gr.heatherMid);
    }
    // The near heath is a patchwork: lighter grass, darker peat and moss in flat patches, larger the nearer.
    for (let q = 0; q < 26; q++) {
      const x = -400 + 398 * r(), y = -58 - 180 * r(), big = 0.5 + (-y - 58) / 180;
      if (!inside(x, y, 46)) continue;
      let j = 2;
      for (let k = 2; k < MOUNDS; k++) if (y < LINE_Y[k] - 6) j = k;
      c.ellipse(x, y, (12 + 22 * r()) * big, (1.6 + 2.6 * r()) * big, [Gr["c" + j], Gr["m" + Math.min(MOUNDS - 1, j + 1)], Gr.moss, Gr["m" + Math.max(2, j - 1)]][q % 4]);
    }
    // A footpath of sand from the track down toward the window's lower edge, one width all the way.
    const way = (f) => [-150 - 46 * f - 14 * Math.sin(f * 3.6), -54 - 192 * f];
    for (const [ink0, off, half] of [[Gr.pathShade, 1.5, 5], [Gr.path, 0, 4]]) {
      const left = [], right = [];
      for (let q = 0; q <= 24; q++) {
        const [x, y] = way(q / 24);
        left.push([x - half + off, y - off]);
        right.push([x + half + off, y - off]);
      }
      c.poly([...left, ...right.reverse()], ink0);
    }
  }
  back.push(ground.item());

  // ---- the track going away, its poles and wires ----
  const N = 160, mid = [];
  for (let i = 0; i <= N; i++) {
    const u = i / N, v = 1 - u, B = BEND;
    const x = v * v * v * B[0][0] + 3 * v * v * u * B[1][0] + 3 * v * u * u * B[2][0] + u * u * u * B[3][0];
    const y = v * v * v * B[0][1] + 3 * v * v * u * B[1][1] + 3 * v * u * u * B[2][1] + u * u * u * B[3][1];
    mid.push({u, x, y, s: y / TRACK});
  }
  for (let i = 0; i <= N; i++) {
    const a = mid[Math.max(0, i - 1)], b = mid[Math.min(N, i + 1)], len = Math.hypot(b.x - a.x, b.y - a.y);
    mid[i].nx = (b.y - a.y) / len;
    mid[i].ny = -(b.x - a.x) / len;
  }
  const off = (m, d) => [m.x + m.nx * d * m.s, m.y + m.ny * d * m.s];
  const atU = (u) => mid[Math.max(0, Math.min(N, Math.round(u * N)))];
  const poles = POLE_U.map((u, k) => {
    const m = atU(u), [fx, fy] = off(m, 14);
    return {k, x: Math.round(fx), foot: Math.round(fy), h: POLE.h * m.s, s: m.s, arm: k === 0 ? 7 : Math.max(1.5, 9 * m.s)};
  });
  const away = area("away", "away", -560, -56, -200, 116);
  {
    const c = away.c, scr = fadeScreen(c, -455, -512);
    for (let i = 0; i < N; i += 4) {
      const a = mid[i], b = mid[i + 4];
      c.poly([off(a, 11), off(b, 11), off(b, -12), off(a, -12)], A["a" + Math.min(9, Math.floor(a.u * 10))], scr);
    }
    const sOf = curveFn(mid.map((m) => [m.x, m.s]));
    // The sleepers, closer together the further off, until they are too small to tell apart.
    let i = 0;
    while (i < N && mid[i].s > 0.3) {
      const m = mid[i], w = Math.max(1, Math.round(3 * m.s)), x = Math.round(m.x);
      c.box(x, m.y - 8 * m.s, x + w, m.y + 8 * m.s, A["s" + Math.min(3, Math.floor(m.u * 6))], scr);
      let d = 0;
      const step = 9 * m.s * m.s;
      while (i < N && d < step) { d += Math.hypot(mid[i + 1].x - mid[i].x, mid[i + 1].y - mid[i].y); i += 1; }
    }
    // The rails, each a top and a web while they can be told apart, then one row, then nothing.
    for (const d of [5, -5]) {
      const f = curveFn(mid.map((m) => off(m, d)));
      const cuts = [-500, -470, -440, -400, -330, -262];
      for (let k = 0; k + 1 < cuts.length; k++) {
        const x0 = cuts[k], x1 = cuts[k + 1], s = sOf((x0 + x1) / 2), inkWeb = A["r" + Math.max(0, 3 - k)];
        if (s < 0.1) continue;
        runs(c, x0, x1, (x) => f(x) - 1, 1, inkWeb, scr);
        if (s > 0.45) runs(c, x0, x1, f, 1, A.railTop, scr);
      }
    }
    // The poles stand solid, each in a paler ink than the one before it.
    for (const p of poles) {
      const w = p.s > 0.75 ? 3 : p.s > 0.35 ? 2 : 1, top = p.foot + Math.round(p.h), inkP = A["p" + p.k];
      c.box(p.x - 1, p.foot, p.x - 1 + w, top, inkP);
      const th = Math.max(1, Math.round(2 * p.s));
      for (const down of [8, 16]) {
        const y = top - Math.round(down * p.s);
        if (down === 16 && p.s < 0.3) continue;
        c.box(Math.round(p.x - p.arm), y, Math.round(p.x + p.arm) + 1, y + th, inkP);
      }
    }
  }
  back.push(away.item());

  // The wires: three from the strip's pole to the next, then two, then one, each sagging between its poles.
  const strip = {k: -1, x: POLE.x, foot: POLE.foot, h: POLE.h, s: 1};
  const hang = (p, n) => p.foot + Math.round(p.h) + [1, 2, 2][n] - Math.round([0, 8, 16][n] * p.s);
  const wireFn = (a, b, n, sag) => {
    const ya = hang(a, n), yb = hang(b, n);
    return (x) => {
      const f = (x - a.x) / (b.x - a.x);
      return ya + (yb - ya) * f - 4 * sag * f * (1 - f);
    };
  };
  const SAG0 = 12;
  const topWire = wireFn(strip, poles[0], 0, SAG0);
  const wires = area("wires", "away", -330, 60, 0, 124);
  const wiresFar = area("wiresFar", "away", -540, -8, -280, 116);
  {
    const chain = [strip, ...poles];
    for (let k = 0; k + 1 < chain.length; k++) {
      const a = chain[k], b = chain[k + 1], count = k === 0 ? 3 : k < 3 ? 2 : 1;
      for (let n = 0; n < count; n++) {
        const f = wireFn(a, b, n, k === 0 ? SAG0 : 0.05 * (a.x - b.x) * b.s);
        if (k === 0) {
          const cuts = [b.x, -240, -170, -100, a.x];
          for (let q = 0; q < 4; q++) runs(wires.c, cuts[q], cuts[q + 1], f, 1, A["w" + (3 - q)]);
        } else {
          runs(wiresFar.c, b.x, a.x, f, 1, A["p" + b.k]);
        }
      }
    }
    // On to the right, out of the window.
    for (let n = 0; n < 3; n++) runs(wires.c, strip.x, 0, (x) => hang(strip, n) - 0.012 * (x - strip.x) * (x - strip.x) + 0.3 * (x - strip.x), 1, A.w0);
  }
  back.push(wiresFar.item(), wires.item());

  // ---- the track across the strip ----
  const track = area("track", "track", -262, -58, 0, -27);
  {
    const c = track.c, r = rng(4);
    // The bed of ballast, its far edge under the platform and its near shoulder in shade, uneven along its foot.
    const foot = [];
    for (let x = -262; x <= 0; x += 6.55) foot.push([x, TRACK - 12.5 - 2 * r()]);
    c.poly([[-262, TRACK + 11], [0, TRACK + 11], [0, TRACK - 12], ...foot.reverse()], Tk.ballastShade);
    c.box(-262, TRACK - 9, 0, TRACK + 11, Tk.ballast);
    c.box(-262, TRACK + 9, -30, TRACK + 11, Tk.ballastShade);
    for (let q = 0; q < 70; q++) {
      const x = Math.round(-262 + 260 * r()), y = Math.round(TRACK - 9 + 18 * r());
      c.box(x, y, x + 1 + (q % 3 === 0 ? 1 : 0), y + 1, q % 2 ? Tk.ballastLit : Tk.ballastShade);
    }
    for (let x = -258; x < -2; x += 9) {
      c.box(x, TRACK - 8, x + 3, TRACK + 8, Tk.sleeper);
      c.box(x, TRACK - 8, x + 1, TRACK + 8, Tk.sleeperLit);
    }
    for (const d of [5, -5]) {
      c.box(-262, TRACK + d - 2, 0, TRACK + d - 1, Tk.key);
      c.box(-262, TRACK + d - 1, 0, TRACK + d, Tk.railWeb);
      c.box(-262, TRACK + d, 0, TRACK + d + 1, Tk.railTop);
    }
  }
  back.push(track.item());

  // ---- the platform: planks seen from a little above, an edge board, posts in the shade under it ----
  const PL = {x0: -240, x1: -30, back: S + 3, lip: S - 5, foot: S - 10};
  const platform = area("platform", "track", -258, S - 11, -28, S + 4);
  {
    const c = platform.c;
    c.box(PL.x0, PL.foot, PL.x1, PL.lip, Tk.face);
    for (let x = PL.x0 + 6; x < PL.x1 - 2; x += 15) c.box(x, PL.foot, x + 2, PL.lip - 2, Tk.post);
    c.poly([[PL.x0, PL.lip], [PL.x0, PL.foot], [PL.x0 - 16, PL.foot]], Tk.k4);
    runs(c, PL.x0 - 16, PL.x0, (x) => PL.foot + (x - (PL.x0 - 16)) * (PL.lip - PL.foot) / 16, 1, Tk.lip);
    const toneAt = (x) => Math.round(5 * smooth(-240, -40, x));
    toned(c, [[PL.x0, PL.lip], [PL.x1, PL.lip], [PL.x1, PL.back], [PL.x0, PL.back]], 0, PL.x0, PL.x1, toneAt, (q) => Tk["k" + q]);
    for (let x = PL.x0 + 5; x < PL.x1; x += 7) c.box(x, PL.lip, x + 1, PL.back, Tk.joint);
    c.box(PL.x0 - 1, PL.lip - 2, PL.x1 + 1, PL.lip, Tk.lip);
    c.box(PL.x0 - 1, PL.lip - 3, PL.x1 + 1, PL.lip - 2, Tk.key);
    c.box(PL.x1 - 1, PL.foot, PL.x1, PL.lip - 2, Tk.key);
  }
  back.push(platform.item());

  // ---- what grows and lies on the near heath: heather, tufts, stones, a stack of sleepers, a milestone ----
  const HI = {body: Gr.heather, lit: Gr.heatherLit, shade: Gr.heatherShade, deep: Gr.heatherDeep, fleck: Gr.fleck};
  const floraFar = area("floraFar", "ground", -420, -124, 0, -44);
  const floraNear = area("floraNear", "ground", -470, -244, 0, -86);
  const tuftsNear = area("tuftsNear", "ground", -470, -244, 0, -86);
  {
    const r = rng(11);
    const onPath = (x, y) => { const f = (-54 - y) / 192; return f > -0.05 && f < 1.05 && Math.abs(x - (-150 - 46 * f - 14 * Math.sin(f * 3.6))) < 12; };
    const taken = [[-43, -86, 34], [-196, -64, 12], [-100, -84, 12], [-28, -122, 12]];
    const spot = (y0, y1, margin) => {
      for (let tries = 0; tries < 60; tries++) {
        const x = -440 + 438 * r(), y = y0 + (y1 - y0) * r();
        if (inside(x, y, margin) && !onPath(x, y) && !taken.some(([tx, ty, d]) => Math.abs(x - tx) < d && Math.abs(y - ty) < d * 0.6)) return [x, y];
      }
      return null;
    };
    // The shoulder under the ballast: tufts and small heather along it.
    for (let q = 0; q < 26; q++) {
      const x = -268 + 266 * (q + r()) / 26, y = TRACK - 13 - 3 * r();
      if (onPath(x, y)) continue;
      if (q % 4 === 1) heather(floraFar.c, x, y - 2, 6 + 4 * r(), 3.5 + 2 * r(), HI, 200 + q);
      else tuft(floraFar.c, x, y - 1, 3 + 3 * r(), 300 + q, q % 3 ? Gr.straw : Gr.grass);
    }
    for (let q = 0; q < 9; q++) {
      const p = spot(-66, -92, 30);
      if (!p) continue;
      heather(floraFar.c, p[0], p[1], 8 + 6 * r(), 4.5 + 3 * r(), HI, 400 + q);
    }
    for (let q = 0; q < 20; q++) {
      const p = spot(-62, -100, 24);
      if (!p) continue;
      tuft(floraFar.c, p[0], p[1], 3 + 3.5 * r(), 500 + q, q % 3 ? Gr.straw : Gr.grass);
    }
    stone(floraFar.c, -214, -72, 8, 5, Gr, 0.4);
    // The near heath: the largest clumps lowest.
    for (const [x, y, rx, ry] of [[-176, -108, 17, 10], [-232, -122, 20, 12], [-62, -128, 24, 14], [-128, -142, 22, 13], [-262, -172, 27, 16], [-190, -182, 30, 18], [-84, -190, 32, 19], [-16, -176, 24, 15], [-300, -212, 26, 15], [-140, -220, 28, 14], [-236, -228, 30, 15], [-46, -232, 26, 13]]) {
      heather(floraNear.c, x, y, rx, ry, HI, 40 - x);
    }
    for (let q = 0; q < 10; q++) {
      const p = spot(-100, -236, 26);
      if (!p) continue;
      const big = 0.4 + 0.6 * (-p[1] - 100) / 116;
      heather(floraNear.c, p[0], p[1], 8 + 12 * big + 4 * r(), 5 + 7 * big + 2 * r(), HI, 600 + q);
    }
    stone(tuftsNear.c, -112, -112, 15, 10, Gr, 0.35);
    stone(tuftsNear.c, -224, -152, 11, 7, Gr, 0.3);
    stone(tuftsNear.c, -40, -206, 20, 12, Gr, 0.4);
    for (let q = 0; q < 40; q++) {
      const p = spot(-98, -240, 22);
      if (!p) continue;
      tuft(tuftsNear.c, p[0], p[1], 4 + 3 * r() + 5 * (-p[1] - 100) / 116, 700 + q, q % 3 ? Gr.straw : Gr.grass);
    }
  }
  back.push(floraFar.item(), floraNear.item(), tuftsNear.item());
  // A stack of spare sleepers on the heath by the track, and the milestone at the track's side.
  const stack = area("stack", "track", -70, -100, 0, -42);
  {
    const c = stack.c, x0 = -66, x1 = -20, y = -98;
    c.box(x0 + 3, y - 1, x1 + 2, y + 2, Tk.key);
    const IN = [0, 3, 1, 4], OUT = [2, 0, 3, 5];
    for (let k = 0; k < 4; k++) {
      const xa = x0 + IN[k], xb = x1 - OUT[k], yk = y + k * 6;
      c.box(xb, yk - 1, xb + 1, yk + 4, Tk.key);
      c.box(xa, yk, xb, yk + 5, Tk.sleeper);
      c.box(xa, yk + 4, xb, yk + 5, Tk.sleeperLit);
      c.box(xa, yk, xa + 5, yk + 5, Tk.end);
      c.box(xa + 1, yk + 1, xa + 4, yk + 3, Tk.post);
      c.box(xa, yk - 1, xb, yk, Tk.sleeperDark);
    }
    c.box(-11, -57, -4, -45, Tk.key);
    c.box(-12, -56, -5, -44, Tk.mile);
    c.box(-8, -56, -5, -44, Tk.mileShade);
    c.box(-12, -47, -5, -44, Tk.mileCap);
  }
  back.push(stack.item());

  // ---- the telegraph pole in the strip ----
  const pole = area("pole", "iron", POLE.x - 12, POLE.foot - 2, POLE.x + 12, POLE.foot + POLE.h + 6);
  {
    const c = pole.c, x = POLE.x, top = POLE.foot + POLE.h;
    c.box(x, POLE.foot - 1, x + 3, top - 1, I.key);
    c.box(x - 2, POLE.foot, x + 2, top, I.pole);
    c.box(x - 2, POLE.foot, x - 1, top, I.poleLit);
    c.box(x + 1, POLE.foot, x + 2, top, I.poleDark);
    c.box(x - 2, POLE.foot, x + 2, POLE.foot + 14, I.poleDark);
    c.poly([[x - 2, top], [x + 2, top], [x, top + 2]], I.poleDark);
    for (const down of [8, 16]) {
      const y = top - down;
      c.box(x - 8, y - 1, x + 10, y + 1, I.key);
      c.box(x - 9, y, x + 9, y + 2, I.pole);
      c.box(x - 9, y + 1, x + 9, y + 2, I.poleLit);
      for (const ix of [-8, -4, 3, 7]) {
        c.box(x + ix, y + 2, x + ix + 2, y + 5, I.insul);
        c.box(x + ix, y + 3, x + ix + 2, y + 4, I.birdGrey);
      }
    }
    c.box(x - 1, top + 1, x + 1, top + 4, I.insul);
    // A brace from the pole to its lower arm, in runs of whole pixels.
    runs(c, x - 8, x - 2, (xx) => top - 16 - (xx - (x - 8)) * 1.2 - 1, 2, I.poleDark);
  }

  // ---- the cottage ----
  // x from its middle, y up from the platform's top where he walks.
  const HW = 51, BASE = 3, WALL = 42, EAVE = 40, RIDGE = 68, EH = 57, RH = 51;
  const DOOR = {x0: -8, x1: 16, top: 31};
  const WIN = {x0: 24, x1: 42, y0: 14, y1: 33};
  const BENCH = {x0: -47, x1: -13};
  const cab = area("cabin", "house", CAB - 66, S, CAB + 78, S + 48);
  {
    const raw = cab.c;
    const c = {
      box: (x0, y0, x1, y1, ink0, sc) => raw.box(CAB + x0, S + y0, CAB + x1, S + y1, ink0, sc),
      poly: (pts, ink0, sc) => raw.poly(pts.map(([x, y]) => [CAB + x, S + y]), ink0, sc),
      ellipse: (cx, cy, rx, ry, ink0, sc) => raw.ellipse(CAB + cx, S + cy, rx, ry, ink0, sc),
    };
    c.box(HW, BASE - 1, HW + 1, WALL - 2, C.key);
    c.box(-HW, BASE - 1, HW + 1, BASE, C.key);
    const toneAt = (x) => Math.round(7 * smooth(-30, HW, x));
    wall(c, -HW, BASE, HW, WALL, [], toneAt, (q) => C["w" + q]);
    c.box(-HW, WALL - 6, HW, WALL, C.wallShadow);
    for (let x = -HW + 6; x < HW - 3; x += 5) {
      if (x > DOOR.x0 - 4 && x < DOOR.x1 + 2) continue;
      if (x > WIN.x0 - 4 && x < WIN.x1 + 2) continue;
      c.box(x, BASE + 3, x + 1, WALL, C.batten);
    }
    c.box(-HW, BASE, HW, BASE + 3, C.plinth);
    c.box(-HW, BASE, -HW + 3, WALL, C.white);
    c.box(HW - 3, BASE, HW, WALL, C.whiteShade);
    // The door, a step before it.
    door(c, DOOR.x0, DOOR.x1, BASE, DOOR.top, {frame: C.white, leaf: C.door, leafDark: C.doorDark, glass: C.glass, brass: C.brass}, {pane: true, handle: "left"});
    c.box(DOOR.x0 - 3, BASE - 2, DOOR.x1 + 3, BASE, C.plinth);
    c.box(DOOR.x0 - 3, BASE - 1, DOOR.x1 + 3, BASE, C.churnLit);
    // The window: glass, a white frame and a cross of bars, curtains, a box of geraniums under it.
    c.box(WIN.x0, WIN.y0, WIN.x1, WIN.y1, C.glass);
    c.poly([[WIN.x0 + 2, WIN.y1 - 2], [WIN.x0 + 7, WIN.y1 - 2], [WIN.x0 + 14, WIN.y0 + 2], [WIN.x0 + 9, WIN.y0 + 2]], C.glassLit);
    c.poly([[WIN.x0, WIN.y1], [WIN.x0 + 6, WIN.y1], [WIN.x0 + 2, WIN.y1 - 8], [WIN.x0, WIN.y1 - 10]], C.white);
    c.poly([[WIN.x1, WIN.y1], [WIN.x1 - 6, WIN.y1], [WIN.x1 - 2, WIN.y1 - 8], [WIN.x1, WIN.y1 - 10]], C.white);
    windowFrame(c, WIN.x0, WIN.y0, WIN.x1, WIN.y1, {frame: C.white, frameShade: C.whiteShade});
    c.box(WIN.x0 - 3, WIN.y0 - 6, WIN.x1 + 3, WIN.y0 - 2, C.barrelShade);
    c.box(WIN.x0 - 3, WIN.y0 - 3, WIN.x1 + 3, WIN.y0 - 2, C.barrel);
    for (let q = 0; q < 6; q++) {
      const x = WIN.x0 - 1 + q * 3.8;
      c.ellipse(x + 1, WIN.y0 - 0.8, 2, 1.6, C.leaf);
      c.box(Math.round(x), WIN.y0, Math.round(x) + 2, WIN.y0 + 2, C.bloom);
    }
    // The halt's name board over the bench: a white board with its letters as dark strokes.
    c.box(BENCH.x0 + 1, 27, BENCH.x1 + 1, 36, C.key);
    c.box(BENCH.x0, 28, BENCH.x1, 37, C.signInk);
    c.box(BENCH.x0 + 1, 29, BENCH.x1 - 1, 36, C.white);
    for (const [x, w] of [[4, 3], [8, 2], [11, 4], [16, 2], [19, 3], [23, 4], [28, 2]]) c.box(BENCH.x0 + x, 31, BENCH.x0 + x + w, 34, C.signInk);
    // The bench against the wall: legs, a seat 3 over the planks, a back of two slats.
    for (const x of [BENCH.x0 + 1, BENCH.x1 - 3]) {
      c.box(x, 0, x + 2, 3, C.benchDark);
      c.box(x, 3, x + 2, 14, C.bench);
    }
    c.box(BENCH.x0, 2, BENCH.x1, 4, C.benchDark);
    c.box(BENCH.x0, 3, BENCH.x1, 4, C.benchLit);
    for (const y of [7, 11]) {
      c.box(BENCH.x0, y, BENCH.x1, y + 3, C.bench);
      c.box(BENCH.x0, y + 2, BENCH.x1, y + 3, C.benchLit);
    }
    // A rain barrel at the wall's left corner, under a downpipe.
    c.box(-HW - 5, 14, -HW - 3, EAVE, C.churnShade);
    c.box(-HW - 10, 1, -HW, 15, C.barrel);
    c.box(-HW - 4, 1, -HW, 15, C.barrelShade);
    c.box(-HW - 10, 4, -HW, 5, C.hoop);
    c.box(-HW - 10, 11, -HW, 12, C.hoop);
    c.box(-HW - 10, 14, -HW, 15, C.hoop);
    // Two milk churns on the platform at the wall's right end.
    for (const [x, h] of [[57, 14], [67, 12]]) {
      c.box(x + 1, 0, x + 9, h - 3, C.key);
      c.box(x, 1, x + 8, h - 2, C.churn);
      c.box(x, 1, x + 2, h - 2, C.churnLit);
      c.box(x + 6, 1, x + 8, h - 2, C.churnShade);
      c.box(x + 2, h - 2, x + 6, h + 1, C.churn);
      c.box(x + 1, h + 1, x + 7, h + 2, C.churnShade);
      c.box(x + 1, h - 5, x + 7, h - 4, C.churnShade);
    }
  }
  const roofP = area("roof", "roof", CAB - 62, S + 32, CAB + 62, S + 90);
  {
    const raw = roofP.c;
    const c = {
      box: (x0, y0, x1, y1, ink0, sc) => raw.box(CAB + x0, S + y0, CAB + x1, S + y1, ink0, sc),
      poly: (pts, ink0, sc) => raw.poly(pts.map(([x, y]) => [CAB + x, S + y]), ink0, sc),
    };
    // The chimney behind the ridge.
    c.box(21, RIDGE - 6, 33, 82, Rf.key);
    c.box(20, RIDGE - 6, 26, 83, Rf.brick);
    c.box(26, RIDGE - 6, 32, 83, Rf.brickShade);
    c.box(20, RIDGE - 6, 22, 83, Rf.brickLit);
    for (const y of [72, 76, 80]) c.box(20, y, 32, y + 1, Rf.brickShade);
    c.box(18, 83, 34, 86, Rf.cap);
    c.box(18, 85, 27, 86, Rf.brickLit);
    roof(c, -EH, EH, EAVE, RIDGE, EH - RH, EH - RH, (x) => Math.round(5 * smooth(-34, EH, x)), (q) => Rf["s" + q], {key: Rf.key, eave: Rf.eave, board: Rf.board});
    // The tiles: courses along the roof, and a tile here and there lighter or darker than its row.
    const r = rng(77);
    for (let y = EAVE + 5; y < RIDGE - 1; y += 5) {
      const inset = (EH - RH) * (y - EAVE) / (RIDGE - EAVE);
      c.box(-EH + inset + 1, y, EH - inset - 1, y + 1, Rf.course);
    }
    for (let q = 0; q < 34; q++) {
      const row = Math.floor(5 * r()), x = Math.round(-RH + 2 + (2 * RH - 8) * r()), y = EAVE + 1 + row * 5;
      c.box(x, y, x + 3, y + 4, x < 4 ? (q % 3 ? Rf.tileLit : Rf.s1) : (q % 3 ? Rf.s5 : Rf.s3));
    }
    c.box(-RH - 1, RIDGE - 1, RH + 1, RIDGE + 1, Rf.course);
    c.box(-RH - 1, RIDGE, 6, RIDGE + 1, Rf.tileLit);
    c.poly([[-EH - 1, EAVE - 2], [-EH + 2, EAVE - 2], [-RH + 2, RIDGE + 1], [-RH - 1, RIDGE + 1]], Rf.white);
    c.poly([[EH + 1, EAVE - 2], [EH - 2, EAVE - 2], [RH - 2, RIDGE + 1], [RH + 1, RIDGE + 1]], Rf.whiteShade);
  }

  // ---- the signal: a post with its ladder, the arm at stop, and the lamp's case with its round lens ----
  const LAMP = {x0: PX + 4, x1: PX + 21, y0: S + 38, y1: S + 55};
  const signal = area("signal", "iron", PX - 14, S, PX + 44, S + 84);
  {
    const c = signal.c, Y = (y) => S + y;
    // The post, black at its foot and white above, lit to the left.
    c.box(PX - 1, Y(1), PX + 3, Y(75), I.key);
    c.box(PX - 2, Y(2), PX + 2, Y(76), I.post);
    c.box(PX, Y(2), PX + 2, Y(76), I.postShade);
    c.box(PX - 3, Y(1), PX + 3, Y(13), I.iron);
    c.box(PX - 3, Y(1), PX - 2, Y(13), I.ironLit);
    c.poly([[PX - 3, Y(76)], [PX + 3, Y(76)], [PX, Y(82)]], I.iron);
    // The ladder up its left side.
    c.box(PX - 9, Y(4), PX - 8, Y(60), I.iron);
    for (let y = 8; y < 60; y += 5) c.box(PX - 8, Y(y), PX - 2, Y(y + 1), I.ironLit);
    c.box(PX - 9, Y(59), PX - 2, Y(60), I.iron);
    // The arm at stop: red with a white band, a round end, a short tail behind the post.
    c.box(PX - 8, Y(62), PX + 31, Y(69), I.key);
    c.box(PX - 9, Y(64), PX - 3, Y(69), I.iron);
    c.box(PX - 3, Y(63), PX + 30, Y(70), I.red);
    c.box(PX - 3, Y(63), PX + 30, Y(65), I.redShade);
    c.box(PX + 17, Y(63), PX + 22, Y(70), I.band);
    c.ellipse(PX + 34, Y(65.5), 6.5, 6.5, I.key);
    c.ellipse(PX + 33, Y(66.5), 6.5, 6.5, I.red);
    c.ellipse(PX + 33, Y(66.5), 3.5, 3.5, I.band);
    c.box(PX - 1, Y(65), PX + 2, Y(68), I.iron);
    // The lamp's case: an iron box round the lens, a cap with a vent, a bracket to the post.
    const mx = (LAMP.x0 + LAMP.x1) / 2, my = (LAMP.y0 + LAMP.y1) / 2;
    c.box(PX + 2, Y(43), PX + 4, Y(50), I.iron);
    c.box(LAMP.x1 + 2, LAMP.y0 - 3, LAMP.x1 + 3, LAMP.y1 + 1, I.key);
    c.box(LAMP.x0 - 2, LAMP.y0 - 2, LAMP.x1 + 2, LAMP.y0, I.iron);
    c.box(LAMP.x0 - 2, LAMP.y1, LAMP.x1 + 2, LAMP.y1 + 2, I.iron);
    c.box(LAMP.x0 - 2, LAMP.y0, LAMP.x0, LAMP.y1, I.iron);
    c.box(LAMP.x1, LAMP.y0, LAMP.x1 + 2, LAMP.y1, I.iron);
    roundHole(c, mx, my, 8.5, I.iron);
    c.box(LAMP.x0 - 2, LAMP.y1 + 1, LAMP.x1 + 2, LAMP.y1 + 2, I.ironLit);
    c.poly([[LAMP.x0 - 3, LAMP.y1 + 2], [LAMP.x1 + 3, LAMP.y1 + 2], [LAMP.x1 - 4, LAMP.y1 + 5], [LAMP.x0 + 4, LAMP.y1 + 5]], I.iron);
    c.box(mx - 2, LAMP.y1 + 5, mx + 2, LAMP.y1 + 7, I.iron);
  }
  const L = windowLamp(t, "lamp", "iron", LAMP, 0, 0, {glass: I.glass, glassLit: I.glassLit});

  // ---- the handcar on the track ----
  const car = area("car", "iron", -94, TRACK - 7, -40, TRACK + 22);
  {
    const c = car.c, y = TRACK - 5;
    for (const x of [-82, -54]) {
      c.ellipse(x + 1, y + 4, 5, 5, I.keyLow);
      c.ellipse(x, y + 5, 5, 5, I.wheel);
      c.ellipse(x, y + 5, 3, 3, I.wheelLit);
      c.ellipse(x, y + 5, 1.2, 1.2, I.wheel);
    }
    c.box(-90, y + 7, -44, y + 10, I.keyLow);
    c.box(-91, y + 8, -45, y + 11, I.carDark);
    c.box(-91, y + 10, -45, y + 11, I.carLit);
    c.box(-91, y + 8, -89, y + 11, I.car);
    // The pump: two legs up to a pivot, a beam across it, a grip at each end.
    runs(c, -75, -68, (x) => y + 11 + (x + 75) * 1.1, 2, I.wheel);
    runs(c, -68, -61, (x) => y + 18 - (x + 68) * 1.1, 2, I.wheel);
    c.box(-70, y + 18, -66, y + 21, I.wheel);
    c.box(-69, y + 19, -68, y + 20, I.wheelLit);
    runs(c, -82, -54, (x) => y + 22 - (x + 82) * 0.18, 2, I.wheel);
    c.box(-84, y + 19, -82, y + 25, I.wheel);
    c.box(-54, y + 14, -52, y + 20, I.wheel);
  }

  // ---- what moves on the heath: a wagtail on the wire, and tall straws in the wind ----
  const bird = (c, flick, turned) => {
    c.box(0, 0, 1, 2, I.bird);
    c.ellipse(0.5, 3.5, 3, 2, I.birdGrey);
    c.box(-2, 2, 1, 3, I.birdPale);
    if (turned) {
      c.box(-1, 5, 2, 7, I.bird);
      c.box(-1, 5, 1, 6, I.birdPale);
      c.box(2, 6, 3, 7, I.bird);
    } else {
      c.box(-4, 4, -1, 6, I.bird);
      c.box(-3, 4, -1, 5, I.birdPale);
      c.box(-5, 5, -4, 6, I.bird);
    }
    if (flick > 0) { c.box(3, 4, 5, 5, I.bird); c.box(5, 5, 8, 6, I.bird); }
    else if (flick < 0) { c.box(3, 3, 5, 4, I.bird); c.box(5, 2, 8, 3, I.bird); }
    else c.box(3, 3, 8, 4, I.bird);
  };
  const BW = 16, BH = 9;
  t.flipbook("wagtail", "iron", BW, BH, 54, (k, f) => {
    const flick = k === 10 || k === 11 || k === 14 || k === 15 ? 1 : k === 12 || k === 13 ? -1 : 0;
    bird(canvas(f, 7, BH, BW, BH), flick, k >= 34 && k < 41);
  }, {fps: 6});
  const birdX = -132, birdY = Math.round(topWire(birdX + 0.5)) + 1;
  const birdItem = {id: "wagtail", sprite: "wagtail", anchor: {x: 7 - birdX, y: birdY + BH, fromRight: true}};
  const SW = 32, SH = 36;
  const straws = (name, frames, seed, X0, Y0) => {
    const r = rng(seed), list = [];
    for (let q = 0; q < 6; q++) list.push({x: Math.round(-9 + 18 * (q + r()) / 6), h: Math.round(17 + 13 * r()), lean: -1 + 3.5 * r(), sway: 1.6 + 1.8 * r(), late: 0.5 * q});
    t.flipbook(name, "ground", SW, SH, frames, (k, f) => {
      const c = canvas(f, 16, SH, SW, SH);
      for (const s of list) {
        const d = s.lean + s.sway * Math.sin(2 * Math.PI * k / frames + s.late);
        let a = 0, xa = 0;
        for (let y = 1; y <= s.h; y++) {
          const x = y < s.h ? Math.round(d * (y / s.h) * (y / s.h)) : null;
          if (x !== xa) {
            c.box(s.x + xa, a, s.x + xa + 1, y, a >= s.h - 5 ? Gr.strawLit : Gr.straw);
            a = y;
            xa = x;
          }
        }
        const tip = Math.round(d);
        c.box(s.x + tip, s.h - 4, s.x + tip + 2, s.h, Gr.strawLit);
      }
    }, {fps: 6});
    return {id: name, sprite: name, anchor: {x: 16 - X0, y: Y0 + SH, fromRight: true}};
  };
  const life = [birdItem, straws("strawA", 22, 5, -196, -64), straws("strawB", 28, 6, -100, -84), straws("strawC", 34, 7, -28, -122)];

  // ---- places, the routine, the alarm ----
  t.place("bench", {x: -(CAB + BENCH.x0 + 5), y: S, fromRight: true});
  t.place("signal", {x: -(PX + 6), y: S, fromRight: true});
  t.place("chimney", {x: -(CAB + 26), y: S + 88, fromRight: true});
  t.place("pane", {x: -(CAB + 33), y: S + 23, fromRight: true});
  t.path("bench", "signal", "walk");
  t.routine([{name: "idle", when: "always", place: "bench", pose: "sit", facingRight: false}]);
  t.alarm({place: "signal", pose: "lantern", beamLayer: "beam"});

  // ---- the layers, back to front ----
  t.layer({name: "sky", kind: "sky", cadence: 240, params: {stops: SKY_STOPS}});
  t.layer({name: "aurora", kind: "aurora", cadence: 2});
  t.layer({name: "stars", kind: "stars", cadence: 1});
  t.layer({name: "sun", kind: "sun", cadence: 240});
  t.layer({name: "behind", kind: "eventsBehind", cadence: 1});
  t.layer({name: "clouds", kind: "clouds", cadence: 1});
  t.layer({name: "moon", kind: "moon", cadence: 240});
  t.layer({name: "back", kind: "plates", cadence: 0, items: [...back, pole.item()]});
  t.layer({name: "beam", kind: "beam", cadence: 1, params: L.beam});
  t.layer({name: "land", kind: "plates", cadence: 0, items: [L.glassItem, cab.item(), roofP.item(), signal.item(), car.item()]});
  t.layer({name: "lights", kind: "lights", cadence: 2, params: {fade: 4, lights: [
    {at: "pane", color: "#ffc070", radius: 16, strength: 0.3, breath: {seconds: 13.5, depth: 0.3}, when: ["dark"]},
  ]}});
  t.layer({name: "smoke", kind: "smoke", cadence: 1, params: {at: "chimney", size: 10, strength: 0.7}});
  t.layer({name: "life", kind: "sprites", cadence: 4, items: life});
  t.layer({name: "man", kind: "man", cadence: 1});
  t.layer({name: "events", kind: "eventsFront", cadence: 1, params: {without: ["flag", "maypole"]}});
  t.layer({name: "weather", kind: "weather", cadence: 1, params: {lightning: false}});
  return t.doc();
}
