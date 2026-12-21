// The earth's engine's test case, not a theme: a globe of points in tone that turns by the sun, carries riders and
// rests, drawn by one set of functions in a strip form and a screen form, so that each new thing of the engine is
// proven on both canvases.
//
// The globe is a sphere of 100 pt radius on the canvas, seen from 8 of its radii at 25° north, in cells of 4 pt with a
// tone of 4, so a tone cell is a point. Its sea is a lattice of points spread evenly over the sphere (a Fibonacci
// lattice), dense enough that every tone cell of the disc holds one to the limb; its graticule, every 15°, is laid in
// lines of points just over the sea in a surface of its own, the prime meridian and the equator wider and in a warm
// surface of their own. The globe turns by `sunLongitude` so that the meridian where it is five in the afternoon
// faces the eye, with the sun 75° to its west, so the evening's terminator crosses the disc right of the middle; its
// light's elevation follows `sunLatitude`, so the terminator tips with the season.
//
// Two riders turn with it: the place (tilted to `placeLatitude`, turned to `placeLongitude`) on the ground, and the
// space station (`issLatitude`, `issLongitude`) at its height over the sphere, shown only while the world has it. A
// still ring in tone stands round the limb and a few free marks beside it, so the screen form's tone and free marks
// are in the picture. The question is a loop of light cells going round beside the globe, the urgency a faster red
// one in its place; a meteor seen from above (`meteorBelow`) is a short streak over the globe's face.
//
// Units: the world's unit is the sphere's radius, the sphere's centre at the origin; the canvas's points from its top
// left. The strip's canvas is 128 × 150 cells (512 × 600 pt) anchored at the bottom, the globe in the middle of the
// strip's 240 pt; the screen's is 480 × 270 cells (1 920 × 1 080 pt) with its focus on the globe's centre.

const CELL = 4, TONE = 4;
// The sphere's radius on the canvas, and the eye's distance in radii and its latitude.
const RADIUS = 100, DISTANCE = 8, VIEW_LATITUDE = 25;
// The meridian facing the eye is where it is this many hours after noon, so the sun stands 15° an hour west of it.
const AFTERNOON = 5;
// The sea's points over the whole sphere, and how far over the sea the graticule's lines and the riders stand, in
// radii (the station about 420 km over 6 371).
const SEA_POINTS = 280000, LINE_LIFT = 1.003, PLACE_LIFT = 1.005, STATION_LIFT = 1 + 420 / 6371;
// The graticule's step in degrees, and its lines' points: a step along a line and the offsets across it, in points on
// the canvas at the sphere's radius.
const GRATICULE = 15, ALONG = 0.35, THIN = [-0.225, 0.225], HEAVY = [-0.6, -0.2, 0.2, 0.6];
// The ring round the limb and the free marks beside it, in points from the globe's centre.
const RING = 116, MARKS = 134;
// The question's loop: its radius, the urgency's outer ring's, and how far its centre stands from the globe's, up and
// to the right on the screen and straight up in the strip.
const LOOP = 34, OUTER = 44, ASKED = 170;

// The options cozy.glyphs takes: the strip's canvas and the screen's.
const GLOBE = {
  name: "globe", title: "Globe", author: "cozydev", version: "0.1.0", license: "MIT",
  canvas: {columns: 128, rows: 150, anchor: "bottom", cell: [CELL, CELL], densities: [1], tone: TONE},
  screen: {columns: 480, rows: 270, focus: [0.5, 0.5], cell: [CELL, CELL], densities: [1], tone: TONE},
};

const DEG = Math.PI / 180;

// The point at latitude `lat` and longitude `lon` (degrees, north and east positive) on a sphere of radius `r` about
// the origin, longitude 0 toward the eye (−z) and east to its right (+x), as the engine's turn moves a point.
function onSphere(lat, lon, r) {
  const f = lat * DEG, l = lon * DEG;
  return [r * Math.cos(f) * Math.sin(l), r * Math.sin(f), -r * Math.cos(f) * Math.cos(l)];
}

// The globe's turn in degrees for the sun's longitude: the meridian AFTERNOON hours east of the sun's faces the eye.
// A follow's line through two points; the turn is the same angle whichever way it is folded.
const TURN_LINE = [[-180, 180 - 15 * AFTERNOON], [180, -180 - 15 * AFTERNOON]];

// The canvas's view of the globe: where its centre lies, and the camera that shows a sphere of radius 1 at RADIUS
// points from DISTANCE radii, its field of view over the canvas's height worked out from the silhouette's.
function view(g) {
  const width = g.columns * g.cell.width, height = g.rows * g.cell.height;
  const centre = g.form === "screen" ? [width / 2, height / 2] : [width - 120, height - 300];
  const focal = RADIUS * Math.sqrt(DISTANCE * DISTANCE - 1);
  const fov = 2 * Math.atan(height / 2 / focal) / DEG;
  const eye = [0, DISTANCE * Math.sin(VIEW_LATITUDE * DEG), -DISTANCE * Math.cos(VIEW_LATITUDE * DEG)];
  const camera = g.camera({eye, look: [0, 0, 0], fov, centre});
  // Where the question's loop goes round: beside the ring, up and to the right on the screen, above it in the strip.
  const asked = g.form === "screen"
    ? [centre[0] + ASKED * Math.SQRT1_2, centre[1] - ASKED * Math.SQRT1_2]
    : [centre[0], centre[1] - ASKED];
  return {width, height, centre, camera, asked};
}

// How far a point at latitude `lat` and longitude `lon` lies from the nearest line of the graticule, in points on the
// canvas at the sphere's radius, and whether that line is the prime meridian or the equator.
function offTheLines(lat, lon) {
  const fold = (a) => Math.abs(a - GRATICULE * Math.round(a / GRATICULE));
  const meridian = fold(lon) * Math.cos(lat * DEG) * RADIUS * DEG;
  const parallel = Math.abs(lat) < 90 - GRATICULE / 2 ? fold(lat) * RADIUS * DEG : Infinity;
  return meridian < parallel
    ? {off: meridian, heavy: Math.abs(lon) < GRATICULE / 2}
    : {off: parallel, heavy: Math.abs(lat) < GRATICULE / 2};
}

// The sea's points, `n` of them on a Fibonacci lattice, each as a place, which is its normal too. A point under a
// line of the graticule is left out, so that every tone cell along a line holds a point of the line nearest the eye.
function seaPoints(n, each) {
  const golden = Math.PI * (3 - Math.sqrt(5));
  for (let i = 0; i < n; i++) {
    const y = 1 - 2 * (i + 0.5) / n, r = Math.sqrt(1 - y * y), a = i * golden;
    const p = [r * Math.cos(a), y, r * Math.sin(a)];
    const line = offTheLines(Math.asin(y) / DEG, Math.atan2(p[0], -p[2]) / DEG);
    if (line.off >= Math.max(...(line.heavy ? HEAVY : THIN)) + 0.4) each(p);
  }
}

// The graticule's lines, each point with whether it is on the prime meridian or the equator.
function graticulePoints(each) {
  const stepDegrees = ALONG / RADIUS / DEG;
  // Meridians, to within a step of the poles, their width in longitude widening with the latitude.
  for (let lon = -180 + GRATICULE; lon <= 180; lon += GRATICULE) {
    const heavy = lon === 0, across = heavy ? HEAVY : THIN;
    for (let lat = -90 + stepDegrees; lat < 90; lat += stepDegrees) {
      const spread = 1 / (RADIUS * Math.cos(lat * DEG) * DEG);
      for (const off of across) each(lat, lon + off * spread, heavy);
    }
  }
  // Parallels from 75° south to 75° north.
  for (let lat = -90 + GRATICULE; lat < 90; lat += GRATICULE) {
    const heavy = lat === 0, across = heavy ? HEAVY : THIN;
    const step = stepDegrees / Math.cos(lat * DEG);
    for (let lon = -180; lon < 180; lon += step) {
      for (const off of across) each(lat + off / RADIUS / DEG, lon, heavy);
    }
  }
}

// A rider's points: a small disc of radius `size` degrees about latitude 0 and longitude 0, `lift` radii out, which
// its tilt and turn take to its place.
function riderPoints(size, lift, each) {
  const step = 0.2;
  for (let a = -size; a <= size + 1e-9; a += step) {
    for (let b = -size; b <= size + 1e-9; b += step) {
      if (a * a + b * b <= size * size) each(onSphere(a, b, lift), onSphere(a, b, 1));
    }
  }
}

// A rider's points as a small ball of radius `size` degrees about latitude 0 and longitude 0, `lift` radii out, each
// with the ground's normal under it: a ball looks the same from every side, where a disc on the sphere would thin to a
// line at the limb.
function ballPoints(size, lift, each) {
  const centre = onSphere(0, 0, lift), normal = onSphere(0, 0, 1), r = size * DEG, step = r / 6;
  for (let x = -r; x <= r + 1e-9; x += step) {
    for (let y = -r; y <= r + 1e-9; y += step) {
      for (let z = -r; z <= r + 1e-9; z += step) {
        if (x * x + y * y + z * z <= r * r) each([centre[0] + x, centre[1] + y, centre[2] + z], normal);
      }
    }
  }
}

// A ring of light cells round (x, y), `radius` points out in `around` places, each lit at `base`, and a brighter head
// with a trail of `trail` places going round it, at its share `u` of a turn. A cell two places fall in is lit by the
// brighter.
function goRound(f, x, y, u, ink, radius, around, trail, base) {
  const lit = new Map();
  for (let k = 0; k < around; k++) {
    const a = 2 * Math.PI * k / around;
    const behind = ((u * around - k) % around + around) % around;
    const size = behind < trail ? 1 - (1 - base) * behind / trail : base;
    const column = f.column(x + radius * Math.cos(a)), row = f.row(y + radius * Math.sin(a));
    const key = column + "," + row;
    if (!lit.has(key) || lit.get(key).size < size) lit.set(key, {column, row, size});
  }
  for (const cell of lit.values()) f.put(cell.column, cell.row, {mark: "dot", size: cell.size, ink});
}

function generate() {
  const g = cozy.glyphs(GLOBE);
  const v = view(g);
  g.rim([[-10, 0], [0, 0.6], [15, 0.9]]);
  g.stops([{elevation: -10, side: "both", light: "#ffffff"}, {elevation: 10, side: "both", light: "#ffffff"}]);

  // Every ink before anything is drawn, the ground first; each one colour, so that the picture is the same by day
  // and by night and a tone cell's colour tells its surface.
  g.ink("#04060b");
  // The sea's dots are thresholded by blue noise: Bayer's 8 × 8 tile, fixed to the canvas, would lay its levels in
  // squares that re-shape as the turn moves the light.
  const sea = g.surface({ramp: [g.ink("#020a18"), g.ink("#0c3462"), g.ink("#2468aa"), g.ink("#5aa2e2")], threshold: "blue"});
  const lines = g.surface({ramp: [g.ink("#262a2e"), g.ink("#8a9096"), g.ink("#e4e8ea")], threshold: "bayer"});
  const marked = g.surface({ramp: [g.ink("#3a1406"), g.ink("#b4501c"), g.ink("#ffb070")], threshold: "bayer"});
  const place = g.surface({ramp: [g.ink("#8c1c6c"), g.ink("#ff4cd2")], threshold: "bayer"});
  const station = g.surface({ramp: [g.ink("#2a8e9c"), g.ink("#d2fcff")], threshold: "bayer"});
  const band = g.surface({ramp: [g.ink("#0c2a26"), g.ink("#3a8a76"), g.ink("#9ce8cc")], threshold: "bayer"});
  const spark = g.ink("#e8c6ff"), lamp = g.ink("#ffd27a"), hot = g.ink("#ff5a3c"), streak = g.ink("#fff4d8");

  // 1: the globe, the sea and its graticule in one cloud in tone, turned by the sun's longitude and lit from its
  // latitude, the light from the sun's side, AFTERNOON hours west of the meridian that faces the eye.
  const west = -15 * AFTERNOON * DEG;
  const light = [Math.sin(west), 0, -Math.cos(west)];
  const globe = g.cloud("globe", {
    camera: v.camera, unit: 1 / 4096, sizeAt: DISTANCE, fog: [100, 100], light, ambient: 0.03, back: 0, tone: sea,
  }, (c) => {
    seaPoints(SEA_POINTS, (p) => c.point(p[0], p[1], p[2], {light: 1, normal: p}));
    graticulePoints((lat, lon, heavy) => {
      const p = onSphere(lat, lon, LINE_LIFT), n = onSphere(lat, lon, 1);
      c.point(p[0], p[1], p[2], {light: 1, normal: n, tone: heavy ? marked : lines});
    });
  }).follows({what: "turn", of: "sunLongitude", line: TURN_LINE})
    .follows({what: "lightElevation", of: "sunLatitude", line: [[-90, -90], [90, 90]]});

  // 2: the riders, the place on the ground and the station at its height, each tilted to its latitude and turned to
  // its longitude, and with the globe.
  const rider = (name, surface, size, lift, ambient, latitude, longitude, points = riderPoints) =>
    g.cloud(name, {
      camera: v.camera, unit: 1 / 4096, sizeAt: DISTANCE, fog: [100, 100], light, ambient, back: 0, tone: surface,
      rides: globe,
    }, (c) => points(size, lift, (p, n) => c.point(p[0], p[1], p[2], {light: 1, normal: n})))
      .follows({what: "tilt", of: latitude, line: [[-90, -90], [90, 90]]})
      .follows({what: "turn", of: longitude, line: [[-180, -180], [180, 180]]});
  rider("place", place, 1.6, PLACE_LIFT, 0.7, "placeLatitude", "placeLongitude");
  // The station is two tone cells across, as the design has it, darkened by the night but kept to a floor so that it
  // can be followed there.
  rider("station", station, 3, STATION_LIFT, 0.55, "issLatitude", "issLongitude", ballPoints).when("iss");

  // 3: a still ring in tone round the limb, a point and a half wide, and four free marks beside it.
  g.toneStill("ring", {}, (f) => {
    const [x, y] = v.centre, w = f.cell.width, h = f.cell.height;
    for (let j = Math.floor((y - RING - 2) / h); j <= Math.ceil((y + RING + 2) / h); j++) {
      for (let i = Math.floor((x - RING - 2) / w); i <= Math.ceil((x + RING + 2) / w); i++) {
        if (i < 0 || j < 0 || i >= f.columns || j >= f.rows) continue;
        const d = Math.hypot((i + 0.5) * w - x, (j + 0.5) * h - y);
        if (Math.abs(d - RING) < 0.75) f.tone(i, j, {surface: band, tone: 0.75});
      }
    }
  });
  g.freeStill("marks", (f) => {
    for (const degrees of [30, 150, 210, 330]) {
      const a = degrees * DEG;
      f.mark(v.centre[0] + MARKS * Math.cos(a), v.centre[1] + MARKS * Math.sin(a), {mark: "ring", size: 6, ink: spark});
    }
  });

  // 4: the question, a ring of light cells beside the globe whose bright head goes round once a second; the urgency
  // in its place, red, twice as fast, and with a second ring outside it going round the other way.
  const [ax, ay] = v.asked;
  g.loop("asking", {seconds: 1, every: 2}, (f, k, t) => goRound(f, ax, ay, t, lamp, LOOP, 54, 10, 0.75))
    .when("asking", "!urgent");
  g.loop("urgent", {seconds: 0.5, every: 1}, (f, k, t) => {
    goRound(f, ax, ay, 2 * t, hot, LOOP, 54, 16, 0.8);
    goRound(f, ax, ay, -2 * t, hot, OUTER, 70, 16, 0.8);
  }).when("urgent");

  // 5: a meteor seen from above, a short streak of free dots crossing the globe's face in three quarters of a second,
  // fading as it goes: free marks, so the globe's tone shows round them and no cell's ground is laid over it.
  g.freeClip("streak", {seconds: 0.75, every: 1}, (f, k, t) => {
    const u = t / 0.75, x = v.centre[0] - 50 + 70 * u, y = v.centre[1] - 40 + 45 * u;
    for (let n = 0; n < 4; n++) {
      f.mark(x - 6 * n, y - 4 * n, {mark: "dot", size: CELL * (1 - u * 0.6) * (1 - n / 5), ink: streak});
    }
  }).on("meteorBelow");

  return g.doc();
}
