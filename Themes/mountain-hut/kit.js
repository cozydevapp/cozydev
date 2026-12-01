// The drawing kit, taken from the sketch kit the vision was drawn with (.claude/skills/cozydev-theme/sketch/kit.js),
// with only what Mountain Hut draws with: a sky helper for the theme's own stops, inks worked out against that sky, a
// canvas that counts as a theme's places do, toning in runs of whole columns or rows, the land's edge toward the
// text, a home (wall, door, window and the alarm's light behind a hole), stones, tufts and hummocks.

const INK = {
  indigo: [0.1804, 0.1922, 0.5725],
  blue: [0.0, 0.4706, 0.749],
  orange: [1.0, 0.4235, 0.1843],
  yellow: [1.0, 0.9098, 0.0],
  cream: [0.9608, 0.9373, 0.8784],
};
const INK_ELEVATIONS = [-90, -18, -13, -9, -6, -5, -3, 0, 3, 8, 15, 30];
const SKY_LUMINANCE = 0.8;

function makeSky(STOPS, SATURATION) {
  function rgb(hex) {
    const n = parseInt(hex.slice(1), 16);
    return [(n >> 16) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255];
  }
  function hex(c) {
    const byte = (v) => {
      const b = Math.max(0, Math.min(255, Math.round(v * 255)));
      return (b < 16 ? "0" : "") + b.toString(16);
    };
    return "#" + byte(c[0]) + byte(c[1]) + byte(c[2]);
  }
  const mix = (a, b, f) => a.map((v, i) => v + (b[i] - v) * f);
  const scale = (c, k) => c.map((v) => v * k);
  const luminance = (c) => 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2];
  const clamp01 = (v) => Math.max(0, Math.min(1, v));
  function vivid(c, k) {
    const g = luminance(c);
    return c.map((v) => clamp01(g + (v - g) * k));
  }
  function smoothstep(a, b, x) {
    const t = clamp01((x - a) / (b - a));
    return t * t * (3 - 2 * t);
  }
  function stopsAt(e) {
    const s = STOPS;
    if (e <= s[0].elevation) return [rgb(s[0].top), rgb(s[0].middle), rgb(s[0].horizon)];
    for (let j = 1; j < s.length; j++) {
      if (e < s[j].elevation) {
        const f = (e - s[j - 1].elevation) / (s[j].elevation - s[j - 1].elevation);
        return ["top", "middle", "horizon"].map((key) => mix(rgb(s[j - 1][key]), rgb(s[j][key]), f));
      }
    }
    const last = s[s.length - 1];
    return [rgb(last.top), rgb(last.middle), rgb(last.horizon)];
  }
  function k(e) {
    const [top, middle, horizon] = stopsAt(e);
    return Math.min(1, SKY_LUMINANCE / Math.max(luminance(top), luminance(middle), luminance(horizon), 0.001));
  }
  const night = (e) => smoothstep(-5, -13, e);
  const tone = (c, e) => vivid(scale(c, k(e)), SATURATION);
  const lift = (c, e) => mix(tone(c, e), c, 0.5);
  const nightInk = (c, e) => mix(lift(c, e), scale(tone(INK.indigo, e), 0.55), 0.45 * night(e));
  // A wood at night is a silhouette under the sky, so the night is darker here than Lighthouse's 0.6.
  const dark = (e) => 1 - 0.74 * night(e);
  function at(e, v) {
    const [top, middle, horizon] = stopsAt(e);
    const base = v < 0.55 ? mix(top, middle, v / 0.55) : mix(middle, horizon, (v - 0.55) / 0.45);
    return vivid(scale(base, k(e)), SATURATION);
  }
  function stops(colors) {
    return INK_ELEVATIONS.map((e) => [e, colors(e).map(hex)]);
  }
  // A thing's ink where it stands `v` of the way down the window: its colour under this sky and this night, with
  // `haze` of the sky behind it folded in (0 near, 0.8 far off).
  // The low sun's colour on everything: the horizon's hue, at its strongest from sunset to the end of civil dusk.
  const glow = (e) => {
    const h = at(e, 1), m = Math.max(h[0], h[1], h[2], 0.001);
    const low = smoothstep(14, 2, e) * (1 - night(e));
    return mix([1, 1, 1], scale(h, 1 / m), 0.55 * low);
  };
  const ink = (c, v, haze) => (e) => {
    const sky0 = at(e, v), g = glow(e);
    return mix(scale(tone(c, e), dark(e)).map((x, i) => x * g[i]), sky0, haze);
  };
  // The key plate's ink: the lifted indigo over what is behind, fading out with the night.
  const key = (v) => (e) => mix(at(e, v), scale(lift(INK.indigo, e), dark(e)), 0.55 * (1 - night(e)));
  // A pale thing's ink (snow, whitewash, sailcloth, a cloud's top): `ink` leaves white a quarter of its light at
  // night, a glow over a wide surface. This one is `ink` by day and, from sunset down, turns into the night sky at
  // its own height times `lift`, its tones kept apart by how light they are by day and its hue faintly kept.
  // lift 1.6 is a little lighter than the sky, as moonlit snow is and as Lighthouse's white tower is (R2 warns, and the
  // page says so); 0.8 is a little darker, a silhouette. Give the things that stand on it `ink`, so they are darker.
  // In the hour after sunset the sky is still light and a thing at 1.6 times it glows (none of a vision's frames
  // falls in that hour: shoot one): let the lift grow with the night, (e) => pale(c, v, h, 1.2 + 0.4 * night(e))(e).
  // A thin thing lying on pale ground of several depths (a track, prints) takes the `v` of the ground under it, piece
  // by piece, or it comes out lighter than the ground at night.
  // Not 1: a path or a floor exactly the sky's colour reads as a hole. Under a night sky as dark as #070726 the
  // sky times anything is black, and a white wall wants a night ink of its own.
  const pale = (c, v, haze, lift) => {
    const day = ink(c, v, haze || 0);
    const L = Math.min(1, luminance(c)), hue = c.map((x) => 1 + 0.5 * (x - L));
    const f = (lift === undefined ? 1.6 : lift) * (0.45 + 0.55 * L);
    return (e) => {
      const n = smoothstep(1, -7, e);
      if (n <= 0) return day(e);
      const s = at(e, v);
      return mix(day(e), mix(s.map((x, i) => clamp01(x * f * hue[i])), s, haze || 0), n);
    };
  };
  // More of the low sun on an ink. `ink` lays about half of the horizon's hue on a thing at a low sun, which leaves
  // greens and reds nearly their day colour under a dusk sky. warm(f, a) lays `a` more of it on the ink function f
  // (0.5 turns grass olive and a blue ski petrol), from a sun 14° up down into the night, so the morning frame takes
  // it too: warm(ink(c, v, haze), 0.5). It takes green and blue out, so a red, which has none to lose, hardly moves:
  // a red thing that keeps its day colour at dusk wants an ink a little darker and toward the sky overhead.
  const warm = (f, a) => (e) => {
    const h = at(e, 1), m = Math.max(h[0], h[1], h[2], 0.001);
    const low = smoothstep(14, 2, e) * (1 - night(e));
    return f(e).map((x, i) => clamp01(x * (1 + (h[i] / m - 1) * a * low)));
  };
  // The mist: the sky at the horizon, a little paler.
  const mist = (v, pale) => (e) => mix(at(e, v), scale([1, 1, 1], luminance(at(e, v)) + 0.1), pale || 0);
  return {rgb, hex, mix, scale, luminance, tone, lift, nightInk, dark, night, k, at, stops, ink, pale, warm, key, mist, smoothstep};
}

// A palette from named inks: defs is [[name, (e) => rgb], ...]; returns the inks' indexes by name.
function inkSet(t, sky, name, defs) {
  if (defs.length > 31) throw new Error("palette " + name + " has " + defs.length + " inks");
  t.palette(name, sky.stops((e) => defs.map((d) => d[1](e))));
  const index = {};
  defs.forEach((d, i) => { index[d[0]] = i + 1; });
  return index;
}

function rng(seed) {
  let a = seed >>> 0;
  return function () {
    a = (a + 0x6D2B79F5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const mixc = (a, b, f) => a.map((v, i) => v + (b[i] - v) * f);

// A plate drawn in its own coordinates: x right from `ox`, y UP from the row `oy` of the plate.
function canvas(p, ox, oy, W, H) {
  const X = (x) => ox + x, Y = (y) => oy - y;
  const cl = (pt) => [Math.max(0, Math.min(W, pt[0])), Math.max(0, Math.min(H, pt[1]))];
  return {
    p, X, Y,
    poly(pts, ink, sc) {
      if (pts.length < 3) return;
      if (pts.length > 64) throw new Error("poly of " + pts.length + " points");
      p.poly(pts.map(([x, y]) => cl([X(x), Y(y)])), ink, sc);
    },
    box(x0, y0, x1, y1, ink, sc) {
      const a = cl([X(x0), Y(y1)]), b = cl([X(x1), Y(y0)]);
      if (b[0] - a[0] <= 0 || b[1] - a[1] <= 0) return;
      p.box(a[0], a[1], b[0] - a[0], b[1] - a[1], ink, sc);
    },
    ellipse(cx, cy, rx, ry, ink, sc) {
      const x = X(cx), y = Y(cy);
      if (x - rx >= 0 && x + rx <= W && y - ry >= 0 && y + ry <= H) return p.ellipse(x, y, rx, ry, ink, sc);
      // One that reaches out of the plate is drawn as a polygon cut at its edges.
      if (x + rx <= 0 || x - rx >= W || y + ry <= 0 || y - ry >= H) return;
      const pts = [];
      for (let k = 0; k < 28; k++) pts.push(cl([x + rx * Math.cos(k / 28 * 2 * Math.PI), y + ry * Math.sin(k / 28 * 2 * Math.PI)]));
      p.poly(pts, ink, sc);
    },
    line(x0, y0, x1, y1, w, ink) {
      const m = w / 2 + 0.5;
      const a = [X(x0), Y(y0)], b = [X(x1), Y(y1)];
      for (const q of [a, b]) if (q[0] < m || q[0] > W - m || q[1] < m || q[1] > H - m) return;
      p.line(a[0], a[1], b[0], b[1], w, ink);
    },
  };
}

// A polygon cut to one side of a level or plumb line (Lighthouse's clipPolygon).
function clipPolygon(points, axis, value, keep) {
  const out = [];
  const inside = (p) => keep * (p[axis] - value) >= 0;
  for (let i = 0; i < points.length; i++) {
    const a = points[i], b = points[(i + 1) % points.length];
    const ina = inside(a), inb = inside(b);
    if (ina) out.push(a);
    if (ina !== inb) {
      const f = (value - a[axis]) / (b[axis] - a[axis]);
      out.push([a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f]);
    }
  }
  return out;
}
function clipBand(points, axis, low, high) {
  const cut = clipPolygon(clipPolygon(points, axis, low, 1), axis, high, -1);
  return cut.length >= 3 ? cut : null;
}
const shift = (pts, dx, dy) => pts.map(([x, y]) => [x + dx, y + dy]);

// A convex shape toned across it in runs of whole columns (axis 0) or rows (axis 1), Lighthouse's printToned, in a canvas.
function toned(c, points, axis, from, to, toneAt, inkOf) {
  let start = Math.floor(from);
  while (start < Math.ceil(to)) {
    const tone = toneAt(start + 0.5);
    let end = start + 1;
    while (end < Math.ceil(to) && toneAt(end + 0.5) === tone) end += 1;
    const run = clipBand(points, axis, start, end);
    if (run) c.poly(run, inkOf(tone));
    start = end;
  }
}

// A stone: an ellipse cut level at its foot, toned from its lit top left to its shade, with moss on top.
function stone(c, x, y, rx, ry, I, mossy) {
  const pts = [];
  for (let k = 0; k <= 20; k++) {
    const a = Math.PI * k / 20;
    pts.push([x + rx * Math.cos(a), y + ry * Math.sin(a) * (0.86 + 0.14 * Math.cos(a * 3 + x))]);
  }
  if (I.key) c.poly(shift(pts, 1, -1), I.key);
  c.poly(pts, I.stone);
  const sh = clipPolygon(pts, 0, x + rx * 0.2, 1);
  if (sh.length >= 3) c.poly(sh, I.stoneShade);
  c.ellipse(x - rx * 0.3, y + ry * 0.62, rx * 0.42, ry * 0.24, I.stoneLit);
  if (mossy) {
    const cap = clipPolygon(pts, 1, y + ry * (1 - mossy), 1);
    if (cap.length >= 3) c.poly(cap, I.moss);
    c.ellipse(x - rx * 0.25, y + ry * 0.9, rx * 0.4, ry * 0.12, I.mossLit);
  }
}

// A tuft of grass: three blades in one shape.
function tuft(c, x, y, size, seed, ink) {
  const r = rng(seed);
  const w = size * 0.55;
  c.poly([
    [x - w, y], [x - w * 0.9, y + size * (0.5 + 0.4 * r())], [x - w * 0.3, y + 1],
    [x + (r() - 0.5), y + size * (0.8 + 0.3 * r())], [x + w * 0.3, y + 1], [x + w, y + size * (0.4 + 0.5 * r())], [x + w * 0.8, y],
  ], ink);
}

// A hummock of moss: a low dome with a lit cap toward the light and a deep foot.
function hummock(c, x, y, rx, ry, I) {
  const dome = [];
  for (let k = 0; k <= 12; k++) {
    const a = Math.PI * k / 12;
    dome.push([x + rx * Math.cos(a), y + ry * Math.sin(a)]);
  }
  c.ellipse(x + rx * 0.08, y - 0.5, rx * 1.02, Math.max(1, ry * 0.3), I.deep);
  c.poly(dome, I.body);
  c.ellipse(x - rx * 0.28, y + ry * 0.62, rx * 0.5, Math.max(0.8, ry * 0.26), I.lit);
}

// The halftone a thing dissolves through toward the text: solid right of `full`, nothing left of `gone` (x in the
// canvas's own coordinates).
function fadeScreen(c, full, gone) {
  return cozy.screen(3, 45, 1, {x0: c.X(full), y0: 0, x1: c.X(gone), y1: 0, to: 0});
}

// fadeScreen, leaning: for a far thing with a flat body (a block of houses, a wall, a plain, a bank of cloud), which
// fadeScreen alone would end in a plumb line of dots. Along the row `top` it is solid right of `full` and gone at
// `gone`; lower down it is gone sooner, by `lean` degrees (26 suits a far rank, 12 a near one), so the thing tapers
// toward the text. `level` (1) is how solid it is where it is full. It suits a rank 40 rows tall or more that is gone
// within about 250 pt (a city's roofs). A low rank (hills, a far bank, a cloud floor) or one that fades over 300 pt
// comes out as a level band of dots all the same: draw that as single shapes, each further one in a paler ink, and
// stop the rank where its last whole shape ends.
function leanScreen(c, full, gone, top, lean, level) {
  const A = (lean || 0) * Math.PI / 180, reach = (full - gone) * Math.cos(A);
  return cozy.screen(3, 45, level === undefined ? 1 : level,
    {x0: c.X(full), y0: c.Y(top), x1: c.X(full - reach * Math.cos(A)), y1: c.Y(top - reach * Math.sin(A)), to: 0});
}

// A canvas whose shapes all take a screen unless they bring their own; it draws no lines (a line takes no screen).
function screened(c, sc) {
  return Object.assign({}, c, {
    poly: (pts, ink, s) => c.poly(pts, ink, s || sc),
    box: (x0, y0, x1, y1, ink, s) => c.box(x0, y0, x1, y1, ink, s || sc),
    ellipse: (cx, cy, rx, ry, ink, s) => c.ellipse(cx, cy, rx, ry, ink, s || sc),
    line: () => {},
  });
}

// A plate with a canvas whose (0, 0) is `ox` from its left edge and `oy` rows under its top; item(id, x, y) stands
// that point at x from the window's right edge (negative leftward) and y over the horizon.
function stand(t, name, palette, W, H, ox, oy) {
  const p = t.plate(name, palette, W, H);
  const c = canvas(p, ox, oy, W, H);
  return {
    c, p,
    item: (id, x, y, more) => Object.assign({id, plate: name, anchor: {x: Math.round(-x + ox), y: Math.round(y + oy), fromRight: true}}, more || {}),
  };
}

// A flipbook drawn as a stand is: `frames` frames W by H, draw(k, c) draws frame k in a canvas whose (0, 0) is `ox`
// from the frame's left edge and `oy` rows under its top. item(id, x, y) stands that point x from the window's right
// edge (negative leftward) and y over the horizon, for a `sprites` layer. opts are t.flipbook's ({fps, boil, hold}).
// Draw on whole pixels, a pixel at most between two drawings, and give loops side by side different lengths (M5).
function flip(t, name, palette, W, H, ox, oy, frames, draw, opts) {
  t.flipbook(name, palette, W, H, frames, (k, f) => draw(k, canvas(f, ox, oy, W, H)), opts || {});
  return {item: (id, x, y, more) => Object.assign({id, sprite: name, anchor: {x: Math.round(-x + ox), y: Math.round(y + oy), fromRight: true}}, more || {})};
}

// Plates over one box of the scene, in the scene's own coordinates (x from the window's right edge, negative
// leftward, from x0 to x1; y over the horizon, from y0 up to y1): a new plate is begun when one is nearly full, so
// a drawing of many small things never meets the cap of 256 shapes a plate. `items` are the plates in the order
// they were drawn, for a plates layer.
function pager(t, name, palette, x0, x1, y0, y1) {
  const W = x1 - x0, H = y1 - y0, items = [];
  let cur = null;
  const next = () => {
    const id = name + items.length;
    cur = stand(t, id, palette, W, H, -x0, y1);
    items.push(cur.item(id, 0, 0));
  };
  next();
  const room = () => { if (cur.p.count() >= 250) next(); };
  return {
    items, X: (x) => x - x0, Y: (y) => y1 - y,
    poly: (pts, ink, sc) => { room(); cur.c.poly(pts, ink, sc); },
    box: (a, b, c, d, ink, sc) => { room(); cur.c.box(a, b, c, d, ink, sc); },
    ellipse: (a, b, c, d, ink, sc) => { room(); cur.c.ellipse(a, b, c, d, ink, sc); },
    line: (a, b, c, d, w, ink) => { room(); cur.c.line(a, b, c, d, w, ink); },
  };
}

// The land's edge toward the text: a straight line through E.p (canvas coordinates) with the land on one side and
// the mist on the other, E.d the unit vector pointing out into the mist. edgeOut(E, x, y) is how far out a point is.
function edgeOut(E, x, y) {
  return (x - E.p[0]) * E.d[0] + (y - E.p[1]) * E.d[1];
}
// A polygon cut to the side of the edge where a point's distance out, less `at`, has the sign `keep` asks.
function clipEdge(E, pts, at, keep) {
  const out = [];
  const side = (q) => keep * (edgeOut(E, q[0], q[1]) - at);
  for (let i = 0; i < pts.length; i++) {
    const a = pts[i], b = pts[(i + 1) % pts.length];
    const sa = side(a), sb = side(b);
    if (sa >= 0) out.push(a);
    if ((sa >= 0) !== (sb >= 0)) {
      const f = sa / (sa - sb);
      out.push([a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f]);
    }
  }
  return out;
}
// A shape that ends at the land's edge in a fringe of halftone: solid inside the edge, E.midLevel at E.mid out from
// it, nothing from E.gone out. Two stretches, so that its last dots thin out slowly.
function fadePoly(c, pts, ink, E) {
  const at = (d) => [c.X(E.p[0] + E.d[0] * d), c.Y(E.p[1] + E.d[1] * d)];
  const solid = clipEdge(E, pts, 0, -1);
  if (solid.length >= 3) c.poly(solid, ink);
  const inner = clipEdge(E, clipEdge(E, pts, 0, 1), E.mid, -1);
  const outer = clipEdge(E, clipEdge(E, pts, E.mid, 1), E.gone, -1);
  const [a, b, g] = [at(0), at(E.mid), at(E.gone)];
  if (inner.length >= 3) c.poly(inner, ink, cozy.screen(3, 45, 1, {x0: a[0], y0: a[1], x1: b[0], y1: b[1], to: E.midLevel}));
  if (outer.length >= 3) c.poly(outer, ink, cozy.screen(3, 45, E.midLevel, {x0: b[0], y0: b[1], x1: g[0], y1: g[1], to: 0}));
}
// An edge from two points on it, top then bottom, the mist to the left of the way down.
function landEdge(top, bottom, mid, gone, midLevel) {
  const dx = bottom[0] - top[0], dy = bottom[1] - top[1], len = Math.hypot(dx, dy);
  return {p: top, d: [dy / len, -dx / len], mid, gone, midLevel};
}

// ---- A home. What every theme's house has, whatever it is built of: a wall with a hole for the alarm's light, a
// roof, a door and a window. All are drawn in a stand's canvas (x right, y up from its floor), lit from the left.

// A wall from x0 to x1 and from y0 up to y1, toned across in runs of whole columns (toneAt(x) is a whole number,
// inkOf(tone) its ink), with `holes` left open in it: [{x0, y0, x1, y1}], whole numbers. Nothing else in the wall's
// plate may cover a hole: the key plate goes along the wall's shade side and under its eave, never as a copy of
// the whole wall.
function wall(c, x0, y0, x1, y1, holes, toneAt, inkOf) {
  const cuts = [x0, x1];
  for (const h of holes || []) cuts.push(Math.max(x0, Math.min(x1, h.x0)), Math.max(x0, Math.min(x1, h.x1)));
  cuts.sort((a, b) => a - b);
  for (let k = 0; k + 1 < cuts.length; k++) {
    const a = cuts[k], b = cuts[k + 1];
    if (b - a <= 0) continue;
    const part = (ya, yb) => { if (yb > ya) toned(c, [[a, ya], [b, ya], [b, yb], [a, yb]], 0, a, b, toneAt, inkOf); };
    let y = y0;
    for (const h of (holes || []).filter((q) => q.x0 <= a && q.x1 >= b).sort((p, q) => p.y0 - q.y0)) {
      part(y, Math.min(h.y0, y1));
      y = Math.max(y, h.y1);
    }
    part(y, y1);
  }
}

// A door standing on the row y0, its leaf from x0 to x1 and up to y1: a frame round it, planks, a dark sill.
// o: {frame (2), plank (6), arch (the rise of a round top, 0), pane (true: a small pane of glass), handle ("left" or
// "right")}. I: {frame, leaf, leafDark, glass, brass}. He is 23 wide and 22 tall: a door he uses is 24 or more wide
// and 26 or more tall.
function door(c, x0, x1, y0, y1, I, o) {
  o = o || {};
  const fw = o.frame === undefined ? 2 : o.frame, plank = o.plank || 6, mid = (x0 + x1) / 2, half = (x1 - x0) / 2;
  if (o.arch) c.ellipse(mid, y1, half + fw, o.arch + fw, I.frame);
  c.box(x0 - fw, y0, x1 + fw, y1 + (o.arch ? 0 : fw), I.frame);
  if (o.arch) c.ellipse(mid, y1, half, o.arch, I.leaf);
  c.box(x0, y0, x1, y1, I.leaf);
  for (let x = x0 + plank; x < x1 - 1; x += plank) c.box(x, y0, x + 1, y1, I.leafDark);
  c.box(x0, y0, x1, y0 + 1, I.leafDark);
  if (o.pane && I.glass) {
    const pw = Math.max(4, Math.round((x1 - x0) * 0.34)), px = Math.round(mid - pw / 2), py = y0 + Math.round((y1 - y0) * 0.58);
    c.box(px - 1, py - 1, px + pw + 1, py + 7, I.frame);
    c.box(px, py, px + pw, py + 6, I.glass);
  }
  if (I.brass) {
    const hx = o.handle === "left" ? x0 + 2 : x1 - 4, hy = y0 + Math.round((y1 - y0) * 0.4);
    c.box(hx, hy, hx + 2, hy + 3, I.brass);
  }
}

// A window's frame round a hole in a wall from (x0, y0) to (x1, y1): `frame` wide (2), its right and lower members
// in the shade, and `bars` across the glass ([1, 1] is one plumb and one level: a cross). The glass is not drawn
// here: a window that is only a window gets a box of glass ink under the frame, the alarm's gets windowLamp.
// I: {frame, frameShade}.
function windowFrame(c, x0, y0, x1, y1, I, o) {
  o = o || {};
  const fw = o.frame === undefined ? 2 : o.frame, bars = o.bars || [1, 1], shade = I.frameShade || I.frame;
  c.box(x0 - fw, y1, x1 + fw, y1 + fw, I.frame);
  c.box(x0 - fw, y0 - fw, x1 + fw, y0, shade);
  c.box(x0 - fw, y0, x0, y1, I.frame);
  c.box(x1, y0, x1 + fw, y1, shade);
  for (let k = 1; k <= bars[0]; k++) {
    const x = Math.round(x0 + (x1 - x0) * k / (bars[0] + 1) - 0.5);
    c.box(x, y0, x + 1, y1, I.frame);
  }
  for (let k = 1; k <= bars[1]; k++) {
    const y = Math.round(y0 + (y1 - y0) * k / (bars[1] + 1) - 0.5);
    c.box(x0, y, x1, y + 1, I.frame);
  }
}

// The alarm's light behind a hole (a window in a wall, or a lantern's glass in its frame). `hole` is {x0, y0, x1,
// y1} in a stand whose (0, 0) stands `sx` from the window's right edge (negative leftward) and `sy` over the
// horizon; it should show about 200 pixels between its bars (16 × 16 with one bar does). It makes the place `name`
// at the hole's middle and the plate of the unlit glass, and gives back:
//   beam       the beam layer's params: t.layer({name: "beam", kind: "beam", cadence: 1, params: L.beam})
//   glassItem  the unlit glass, shown only while the light is out
// Lay the layers so: the beam layer UNDER the plates layer that holds the wall or the frame, and glassItem FIRST
// in that plates layer. The lamp then shines through the hole, and the frame's bars lie over it.
// inks: {glass, glassLit} (glassLit, a slanted glint, may be left out).
function windowLamp(t, name, palette, hole, sx, sy, inks) {
  const w = hole.x1 - hole.x0, h = hole.y1 - hole.y0, mx = Math.round(w / 2), my = Math.round(h / 2);
  t.place(name, {x: Math.round(-(sx + hole.x0 + mx)), y: Math.round(sy + hole.y0 + my), fromRight: true});
  const g = stand(t, name, palette, w, h, 0, h);
  g.c.box(0, 0, w, h, inks.glass);
  if (inks.glassLit) g.c.poly([[w * 0.1, h * 0.16], [w * 0.38, h * 0.16], [w * 0.76, h * 0.9], [w * 0.48, h * 0.9]], inks.glassLit);
  return {
    beam: {origin: name, ray: false, lamp: {x: -mx, y: -(h - my), w, h}},
    glassItem: g.item(name, sx + hole.x0, sy + hole.y0, {when: ["not-lit"]}),
  };
}
