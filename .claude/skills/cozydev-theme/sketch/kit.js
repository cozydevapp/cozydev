// The sketch kit: what a vision sketch for Checkpoint 1 is drawn with (../visions.md). A sky helper for a theme's own
// stops (Lighthouse's, with the stops given), inks worked out against that sky, a canvas that counts as a theme's places do,
// toning in runs of whole columns or rows, the land's edge toward the text, a home (wall, roof, door, window and the
// alarm's light behind a hole), rolling ground, and the drawings the forest visions
// share: spruces, pines, hazy ranks of far forest, mossy ground, stones, ferns. shoot.sh copies it beside a
// vision's own sources; a finished theme takes what it needs of it into its own files.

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

// One tier of a spruce: a skirt of boughs about the trunk at x = cx, its lower line at y, th tall, reaching wl to
// the left and wr to the right, its tips hanging `droop` under the line, its lower edge toothed.
function tierShape(cx, y, th, wl, wr, droop, r) {
  const wt = Math.max(1.2, (wl + wr) * 0.07);
  const pts = [[cx - wt, y + th], [cx + wt, y + th], [cx + wr * 0.6, y + th * 0.34], [cx + wr, y - droop]];
  const teeth = Math.min(26, Math.max(2, Math.round((wl + wr) / 8)));
  const n = 2 * teeth;
  for (let j = 1; j < n; j++) {
    const x = wr - (wl + wr) * j / n;
    const w = x > 0 ? wr : wl;
    const sag = droop * Math.pow(Math.abs(x) / w, 1.4);
    const notch = j % 2 === 1 ? 1.5 + 2.2 * r() + th * 0.06 : -0.8 * r();
    pts.push([cx + x, y - sag + notch]);
  }
  pts.push([cx - wl, y - droop], [cx - wl * 0.6, y + th * 0.34]);
  return pts;
}

// A spruce in a canvas, its trunk's foot at (cx, base): h tall, w its half width at the lowest boughs. inks:
// {lit, mid, shade, deep, key, bark, barkShade}; detail 2 is every tone, 1 leaves out the lit rim and the deep
// undersides (a tree further off). Light from the left.
function spruce(c, cx, base, o) {
  const r = rng(o.seed || 1);
  const I = o.inks, detail = o.detail === undefined ? 2 : o.detail;
  const bare = o.bare === undefined ? 0.07 : o.bare;
  const y0 = base + o.h * bare;
  const n = o.tiers || Math.max(5, Math.round(o.h / 13));
  const sp = (o.h * (1 - bare)) / (n + 0.6);
  const tw = Math.max(1.5, o.w * 0.09);
  const tiers = [];
  for (let k = 0; k < n; k++) {
    const f = k / n;
    const w = o.w * Math.pow(1 - f, 0.82) * (0.88 + 0.24 * r()) + 2.5;
    const th = sp * (1.75 + 0.3 * r());
    const droop = Math.min(sp * 0.6, 2 + w * 0.2) * (0.75 + 0.5 * r());
    const lean = (r() - 0.5) * w * 0.1;
    tiers.push({y: y0 + sp * k, th, wl: w * (0.9 + 0.2 * r()) - lean, wr: w * (0.9 + 0.2 * r()) + lean, droop, seed: Math.floor(r() * 1e9)});
  }
  const shapes = tiers.map((q) => tierShape(cx, q.y, q.th, q.wl, q.wr, q.droop, rng(q.seed)));
  // The key plate, a pixel right and down, under everything.
  if (I.key) {
    c.box(cx - tw + 1, base - 1, cx + tw + 1, y0 + sp, I.key);
    for (const s of shapes) c.poly(shift(s, 1, -1), I.key);
  }
  // The trunk, lit to the left.
  c.box(cx - tw, base, cx + tw, y0 + sp * 1.2, I.bark);
  c.box(cx + tw * 0.2, base, cx + tw, y0 + sp * 1.2, I.barkShade);
  // The leader.
  const top = base + o.h;
  c.poly([[cx - 1.3, top - sp * 0.9], [cx, top], [cx + 1.3, top - sp * 0.9]], I.mid);
  for (let k = 0; k < n; k++) {
    const q = tiers[k], s = shapes[k];
    // The bough's shadow on the one below: itself drawn narrower, a few rows down.
    if (detail > 1 && k > 0) {
      c.poly(s.map(([x, y]) => [cx + (x - cx) * 0.78, y - Math.max(2, sp * 0.28)]), I.deep);
    }
    if (detail > 1) {
      // Lit along its upper left edge: the whole bough in the lit ink, then its body a little right and down.
      c.poly(s, I.lit);
      const body = shift(s, 1.6, -Math.max(1.6, sp * 0.16));
      c.poly(body, I.mid);
      const sh = clipPolygon(body, 0, cx + q.wr * 0.16, 1);
      if (sh.length >= 3) c.poly(sh, I.shade);
    } else {
      c.poly(s, I.mid);
      const sh = clipPolygon(s, 0, cx + q.wr * 0.12, 1);
      if (sh.length >= 3) c.poly(sh, I.shade);
    }
  }
}

// A pine: a tall bare trunk toned across, a few stubs, and a crown of flat clumps at its top.
function pine(c, cx, base, o) {
  const r = rng(o.seed || 7);
  const I = o.inks;
  const tw0 = o.tw || Math.max(2.5, o.h * 0.022), tw1 = tw0 * 0.55;
  const crownAt = base + o.h * (o.crownFrom || 0.62);
  const lean = o.lean || 0;
  const xAt = (y) => cx + lean * ((y - base) / o.h) * ((y - base) / o.h);
  // The trunk, in short lengths so that it may lean, key first.
  const segs = 8;
  for (let pass = 0; pass < 2; pass++) {
    for (let k = 0; k < segs; k++) {
      const ya = base + (o.h * 0.93) * k / segs, yb = base + (o.h * 0.93) * (k + 1) / segs;
      const wa = tw0 + (tw1 - tw0) * k / segs, wb = tw0 + (tw1 - tw0) * (k + 1) / segs;
      const xa = xAt(ya), xb = xAt(yb);
      if (pass === 0) {
        if (I.key) c.poly([[xa - wa + 1, ya - 1], [xa + wa + 1, ya - 1], [xb + wb + 1, yb - 1], [xb - wb + 1, yb - 1]], I.key);
      } else {
        c.poly([[xa - wa, ya], [xa + wa, ya], [xb + wb, yb], [xb - wb, yb]], I.bark);
        c.poly([[xa + wa * 0.15, ya], [xa + wa, ya], [xb + wb, yb], [xb + wb * 0.15, yb]], I.barkShade);
        if (k < 3) c.poly([[xa - wa, ya], [xa - wa * 0.45, ya], [xb - wb * 0.45, yb], [xb - wb, yb]], I.barkLit);
      }
    }
  }
  // Dead stubs under the crown.
  for (let k = 0; k < 3; k++) {
    const y = base + o.h * (0.34 + 0.09 * k + 0.04 * r());
    const side = k % 2 === 0 ? -1 : 1, len = 5 + 6 * r();
    c.line(xAt(y), y, xAt(y) + side * len, y + 2 + 2 * r(), 1, I.barkShade);
  }
  // The crown: flat clumps along a few boughs, the lowest reaching furthest out, drawn from the lowest up, each a
  // deep underside, a body, its shade toward the right and a lit cap.
  const clumps = o.clumps || 11;
  const spread = o.w || o.h * 0.2;
  const list = [];
  for (let k = 0; k < clumps; k++) {
    const f = k / (clumps - 1);
    const y = crownAt + (base + o.h - crownAt) * (0.04 + 0.9 * f) + (r() - 0.5) * 3;
    const reach = spread * (1 - 0.8 * f * f);
    const out = reach * [-0.9, 0.85, -0.3, 0.5, -0.7, 0.2, 0.75, -0.5, 0.1, -0.2, 0.3][k % 11] * (0.8 + 0.4 * r());
    const rx = spread * (0.5 - 0.2 * f) * (0.85 + 0.3 * r()) + 5, ry = Math.max(4, rx * (0.4 + 0.08 * r()));
    list.push([xAt(y) + out, y, rx, ry]);
  }
  if (I.key) for (const [x, y, rx, ry] of list) c.ellipse(x + 1, y - 1, rx, ry, I.key);
  for (const [x, y, rx, ry] of list) c.line(xAt(y - ry), y - ry * 1.6, x, y - ry * 0.3, 1.5, I.barkShade);
  for (const [x, y, rx, ry] of list) {
    c.ellipse(x + rx * 0.05, y - ry * 0.4, rx * 0.95, ry * 0.85, I.deep);
    c.ellipse(x, y, rx, ry * 0.86, I.mid);
    c.ellipse(x + rx * 0.34, y - ry * 0.12, rx * 0.64, ry * 0.62, I.shade);
    c.ellipse(x - rx * 0.28, y + ry * 0.34, rx * 0.58, ry * 0.38, I.lit);
  }
}

// A rank of far forest across a canvas from x0 to x1: a toothed line of small spruce tops along crest(x), standing
// on a body that fades down into the mist in rows, from the crown's ink at the crest's lowest valley to the last ink
// at `foot`. inks: [crown, tone1 ... toneN] where toneN is the mist.
function rank(c, x0, x1, foot, crest, o, inks) {
  const r = rng(o.seed || 3);
  let x = x0 - o.spacing;
  let valley = Infinity;
  let pts = [];
  const flush = () => {
    if (pts.length >= 2) {
      const a = pts[0][0], b = pts[pts.length - 1][0];
      c.poly([[a, o.cut], ...pts, [b, o.cut]], inks[0], o.screen);
    }
  };
  // The crowns: polygons of at most 60 points, each from the cut row up over the tops.
  while (x < x1 + o.spacing) {
    const h = o.treeH * (0.6 + 0.8 * r());
    const half = Math.max(1.5, h * (0.2 + 0.1 * r()));
    const y = crest(x);
    valley = Math.min(valley, y);
    if (pts.length === 0) pts.push([x - half, y]);
    pts.push([x - half, y + h * 0.1], [x - half * 0.35, y + h * 0.55], [x, y + h], [x + half * 0.35, y + h * 0.5], [x + half, y + h * 0.08]);
    if (pts.length > 54) {
      pts.push([x + half, y]);
      flush();
      pts = [[x + half - 1, y]];
    }
    x += o.spacing * (0.6 + 0.8 * r());
  }
  flush();
  // The body under the crowns' cut, in rows toward the mist.
  const N = inks.length - 1;
  const topRow = o.cut, rows = topRow - foot;
  for (let k = 0; k < N; k++) {
    const ya = topRow - rows * Math.pow(k / N, o.curve || 1), yb = topRow - rows * Math.pow((k + 1) / N, o.curve || 1);
    c.box(x0, Math.round(yb), x1, Math.round(ya), inks[k + 1], o.screen);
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

// A fern: fronds arching out from a foot, each a narrow leaf with a lit one beside it.
function fern(c, x, y, size, seed, inkA, inkB) {
  const r = rng(seed);
  const fronds = 5 + Math.floor(r() * 3);
  for (let k = 0; k < fronds; k++) {
    const a = Math.PI * (0.12 + 0.76 * (k + 0.5 * r()) / (fronds - 1 + 0.5));
    const len = size * (0.7 + 0.5 * r());
    const tx = x + Math.cos(a) * len, ty = y + Math.sin(a) * len * 0.8 - len * 0.18 * Math.abs(Math.cos(a));
    const mx = x + Math.cos(a) * len * 0.55, my = y + Math.sin(a) * len * 0.7;
    const nx = -Math.sin(a) * size * 0.14, ny = Math.cos(a) * size * 0.14;
    c.poly([[x, y], [mx + nx, my + ny], [tx, ty], [mx - nx, my - ny]], k % 2 === 0 ? inkA : inkB);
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

// A mushroom of the theme's own drawing, for the sketch: a pale stalk and a cap.
function shroom(c, x, y, s, capInk, stalkInk, dotInk) {
  c.box(x - s * 0.18, y, x + s * 0.18, y + s * 0.7, stalkInk);
  const cap = [];
  for (let k = 0; k <= 10; k++) {
    const a = Math.PI * k / 10;
    cap.push([x + s * 0.62 * Math.cos(a), y + s * 0.55 + s * 0.5 * Math.sin(a)]);
  }
  c.poly(cap, capInk);
  if (dotInk && s >= 5) {
    c.box(x - s * 0.3, y + s * 0.72, x - s * 0.3 + 1, y + s * 0.72 + 1, dotInk);
    c.box(x + s * 0.15, y + s * 0.82, x + s * 0.15 + 1, y + s * 0.82 + 1, dotInk);
  }
}

// Rolling ground down a canvas: mounds from the far crest lines to the near. Each is a body in its ink; its crest
// is lit only in lenses here and there, so no line runs across the window.
// lines: [{y, amp, len, seed, ink, crest, lenses, fade, keep, bottom}] far to near; the canvas spans x0..x1 and down to `bottom`.
// A band with a `bottom` of its own is drawn only that far down: give each the row a little under the next band's
// lowest crest, or the bands lie one over the other to the window's foot, every fringe is drawn as many times as
// there are bands (its dots grow fat), and the layer is slow to draw.
function mounds(c, x0, x1, bottom, lines) {
  const foot = bottom;
  for (const m of lines) {
    const bottom = m.bottom === undefined ? foot : m.bottom;
    const r = rng(m.seed);
    const ph = [r() * 6.28, r() * 6.28, r() * 6.28];
    const at = (x) => m.y + m.amp * (0.6 * Math.sin(x / m.len + ph[0]) + 0.3 * Math.sin(x / (m.len * 0.43) + ph[1]) + 0.1 * Math.sin(x / (m.len * 0.19) + ph[2])) + (m.shape ? m.shape(x) : 0);
    const n = 58, pts = [];
    for (let k = 0; k <= n; k++) {
      const x = x0 + (x1 - x0) * k / n;
      pts.push([x, at(x)]);
    }
    if (m.fade) fadePoly(c, [[x0, bottom], ...pts, [x1, bottom]], m.ink, m.fade);
    else c.poly([[x0, bottom], ...pts, [x1, bottom]], m.ink, m.screen);
    m.at = at;
    if (!m.crest) continue;
    const r2 = rng(m.seed * 31 + Math.round(x0));
    const count = m.lenses === undefined ? 7 : m.lenses;
    for (let q = 0; q < count; q++) {
      const mid = x0 + (x1 - x0) * (q + 0.15 + 0.7 * r2()) / count;
      const half = (m.lens || 60) * (0.5 + r2()), thick = (m.rim || 2.5) * (0.7 + 0.6 * r2());
      const top = [], under = [];
      for (let k = 0; k <= 10; k++) {
        const f = -1 + 2 * k / 10, x = Math.max(x0, Math.min(x1, mid + f * half));
        top.push([x, at(x) + 0.2]);
        under.push([x, at(x) - thick * (1 - f * f)]);
      }
      // A band that ends in a fringe keeps its lenses inside the land's edge, or they hang in the mist beyond it.
      if (m.keep ? !m.keep(mid) : m.fade && edgeOut(m.fade, mid, at(mid)) > -half) continue;
      c.poly([...top, ...under.reverse()], m.crest);
    }
  }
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

// A fallen trunk lying across the view: toned from its lit top to its shade, a sawn end to the left, moss on top.
function fallenLog(c, x0, x1, y, r, I) {
  c.box(x0 + 1, y - 1, x1 + 1, y + 2 * r - 1, I.key);
  c.box(x0, y, x1, y + 2 * r, I.bark);
  c.box(x0, y + r * 1.4, x1, y + 2 * r, I.barkLit);
  c.box(x0, y, x1, y + r * 0.7, I.barkShade);
  for (let x = x0 + 9; x < x1 - 4; x += 13) c.box(x, y + r * 0.7, x + 5, y + r * 0.7 + 1, I.barkShade);
  c.ellipse(x0, y + r, r * 0.55, r, I.end);
  c.ellipse(x0, y + r, r * 0.25, r * 0.5, I.bark);
  const rr = rng(Math.round(x0 * 7 + y));
  for (let q = 0; q < 5; q++) {
    const mx = x0 + (x1 - x0) * (0.12 + 0.8 * (q + rr()) / 5), w = 6 + 12 * rr();
    c.ellipse(mx, y + 2 * r - 0.5, w, 2 + rr(), I.moss);
    c.ellipse(mx - w * 0.2, y + 2 * r + 0.6, w * 0.5, 1, I.mossLit);
  }
  c.line(x0 + (x1 - x0) * 0.62, y + 2 * r, x0 + (x1 - x0) * 0.66, y + 2 * r + 8, 1.5, I.barkShade);
}

// Boughs alone, for a tree whose trunk is drawn by itself: tiers from y0 up to y1, their half width from w0 at the
// lowest to w1 at the top. inks as spruce's.
function boughs(c, cx, y0, y1, w0, w1, n, seed, I, detail) {
  const r = rng(seed);
  const sp = (y1 - y0) / n;
  for (let k = 0; k < n; k++) {
    const f = k / (n - 1);
    const w = (w0 + (w1 - w0) * Math.pow(f, 0.9)) * (0.86 + 0.28 * r());
    const th = sp * (1.7 + 0.3 * r());
    const droop = Math.min(sp * 0.7, 3 + w * 0.2) * (0.75 + 0.5 * r());
    const lean = (r() - 0.5) * w * 0.14;
    const wl = w * (0.88 + 0.24 * r()) - lean, wr = w * (0.88 + 0.24 * r()) + lean;
    const y = y0 + sp * k;
    const s = tierShape(cx, y, th, wl, wr, droop, rng(Math.floor(r() * 1e9)));
    if (I.key) c.poly(shift(s, 1, -1), I.key);
    if (detail > 1) {
      c.poly(s.map(([x, yy]) => [cx + (x - cx) * 0.8, yy - Math.max(2, sp * 0.26)]), I.deep);
      c.poly(s, I.lit);
      const body = shift(s, 2, -Math.max(2, sp * 0.14));
      c.poly(body, I.mid);
      if (w > 48) {
        // A wide bough turns into its shade through a halftone, as the lighthouse's top does.
        const sh = clipPolygon(body, 0, cx - wr * 0.1, 1);
        if (sh.length >= 3) c.poly(sh, I.shade, cozy.screen(3, 45, 0, {x0: c.X(cx - wr * 0.1), y0: 0, x1: c.X(cx + wr * 0.62), y1: 0, to: 1}));
      } else {
        const sh = clipPolygon(body, 0, cx + wr * 0.18, 1);
        if (sh.length >= 3) c.poly(sh, I.shade);
      }
    } else {
      c.poly(s, I.mid);
      const sh = clipPolygon(s, 0, cx + wr * 0.14, 1);
      if (sh.length >= 3) c.poly(sh, I.shade);
    }
  }
}

// A far spruce seen from inside the wood: a thin trunk from its foot, and from `crown` up a narrow toothed crown,
// one polygon, all in one hazed ink.
function farSpruce(c, x, foot, o, ink, trunkInk) {
  const r = rng(o.seed);
  c.box(x - o.tw / 2, foot, x + o.tw / 2, foot + o.crown + 12, trunkInk || ink);
  const n = Math.min(14, Math.max(6, Math.round((o.h - o.crown) / (o.step || 26))));
  const sp = (o.h - o.crown) / n;
  const left = [], right = [];
  for (let k = 0; k < n; k++) {
    const f = k / n, y = foot + o.crown + sp * k;
    const w = o.w * (1 - 0.86 * f) * (0.8 + 0.4 * r());
    const d = Math.min(sp * 0.5, 2 + w * 0.2);
    left.push([x - w, y - d], [x - w * 0.42, y + sp * 0.62]);
    right.push([x + w * (0.85 + 0.3 * r()), y - d], [x + w * 0.42, y + sp * 0.62]);
  }
  const pts = [...left, [x, foot + o.h], ...right.reverse()];
  c.poly(pts, ink);
}

// A giant's trunk, its middle at cx and its foot at y = 0: half as wide as hw(y), toned across in whole columns from
// its lit left to its shade, with furrows in its bark, roots at its foot and moss up its lit side. inks: {tones: [..8],
// furrow, moss, mossLit, key}. Returns hw.
function giantTrunk(c, cx, top, o, I) {
  const hw = (y) => o.half + o.flare * Math.exp(-Math.max(0, y) / (o.fall || 13));
  const outline = [];
  const ys = [0, 2, 5, 9, 14, 20, 28, 40, 60, top];
  for (const y of ys) outline.push([cx - hw(y), y]);
  for (const y of ys.slice().reverse()) outline.push([cx + hw(y), y]);
  const W = hw(0);
  const hole = o.hole;
  if (I.key) {
    const k = shift(outline, 1.5, -1);
    c.poly(hole ? clipPolygon(k, 0, hole.x1 + 2, 1) : k, I.key);
  }
  const toneAt = (x) => Math.max(0, Math.min(7, Math.round(7 * Math.pow(Math.max(0, (x - (cx - W * 0.75)) / (W * 1.6)), 0.8))));
  const print = (shape, x0, x1) => { if (shape && shape.length >= 3) toned(c, shape, 0, x0, x1, toneAt, (q) => I.tones[q]); };
  if (hole) {
    // Round a hole (a window the light shows through): left of it, right of it, under it and over it.
    print(clipPolygon(outline, 0, hole.x0, -1), cx - W, hole.x0);
    print(clipPolygon(outline, 0, hole.x1, 1), hole.x1, cx + W);
    const mid = clipBand(outline, 0, hole.x0, hole.x1);
    if (mid) {
      print(clipPolygon(mid, 1, hole.y0, -1), hole.x0, hole.x1);
      print(clipPolygon(mid, 1, hole.y1, 1), hole.x0, hole.x1);
    }
  } else {
    print(outline, cx - W, cx + W);
  }
  const r = rng(o.seed || 5);
  // Furrows: plumb lines of uneven length, more of them toward the foot; none across the hole or what `clear` names.
  const blocked = (x, y0, y1) => (o.clear || []).concat(hole ? [hole] : []).some((b) => x >= b.x0 - 2 && x <= b.x1 + 1 && y1 >= b.y0 - 2 && y0 <= b.y1 + 2);
  for (let q = 0; q < (o.furrows || 0); q++) {
    const x = Math.round(cx - o.half * 0.86 + 2 * o.half * 0.9 * r());
    const y0 = 8 + (top - 60) * r() * r(), len = 14 + 60 * r();
    if (blocked(x, y0, y0 + len)) continue;
    c.box(x, y0, x + 1, Math.min(top, y0 + len), I.furrow);
  }
  // Roots: toes spreading at the foot.
  for (const [dx, w, h] of [[-W * 0.86, W * 0.3, 7], [-W * 0.3, W * 0.22, 5], [W * 0.4, W * 0.26, 6], [W * 0.9, W * 0.3, 8]]) {
    c.ellipse(cx + dx, 1, w, h, dx < 0 ? I.tones[2] : I.tones[6]);
  }
  // Moss up the lit side and over the roots.
  if (I.moss) {
    const m = [];
    for (let k = 0; k <= 8; k++) {
      const y = (o.mossTo || 34) * k / 8;
      m.push([cx - hw(y), y]);
    }
    const inner = m.map(([x, y], k) => [x + (W * 0.34) * (1 - k / 8) * (0.7 + 0.5 * r()) + 2, y]).reverse();
    c.poly([...m, ...inner], I.moss);
    c.ellipse(cx - W * 0.82, 6, W * 0.2, 3, I.mossLit);
    c.ellipse(cx - W * 0.25, 4.5, W * 0.14, 2, I.moss);
    c.ellipse(cx + W * 0.42, 5.5, W * 0.16, 2, I.moss);
  }
  return hw;
}

// A ring of short strokes: a round frame.
function ring(c, cx, cy, r, w, ink) {
  const n = 18;
  for (let k = 0; k < n; k++) {
    const a = 2 * Math.PI * k / n, b = 2 * Math.PI * (k + 1) / n;
    c.line(cx + r * Math.cos(a), cy + r * Math.sin(a), cx + r * Math.cos(b), cy + r * Math.sin(b), w, ink);
  }
}

// The four corner pieces between a square and the circle inside it, so a round hole is left in a wall.
function roundHole(c, cx, cy, r, ink) {
  for (const [sx, sy] of [[1, 1], [-1, 1], [-1, -1], [1, -1]]) {
    const pts = [[cx + sx * r, cy + sy * r]];
    for (let k = 0; k <= 8; k++) {
      const a = (Math.PI / 2) * k / 8;
      pts.push(sx * sy > 0 ? [cx + sx * r * Math.sin(a), cy + sy * r * Math.cos(a)] : [cx + sx * r * Math.cos(a), cy + sy * r * Math.sin(a)]);
    }
    c.poly(pts, ink);
  }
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

// A far thing's body under its outline, from the row `cut` down over `rows` rows: bands in its `tones`, each with
// smaller dots than the one over it, so that it thins out into the sky and no foot shows (no ink is the sky's
// colour). screenOf(level) gives the screen at a level: (level) => leanScreen(c, full, gone, top, lean, level).
function fadeDown(c, x0, x1, cut, rows, tones, screenOf) {
  const N = tones.length;
  for (let k = 0; k < N; k++) {
    const ya = Math.round(cut - rows * k / N), yb = Math.round(cut - rows * (k + 1) / N);
    if (yb < ya) c.box(x0, yb, x1, ya, tones[k], screenOf(1 - Math.pow((k + 0.5) / N, 0.85)));
  }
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

// A plate over the window's right 1024 points: its canvas counts x from the right edge (negative leftward) and y up
// from the horizon; `top` is the row over the horizon of its top.
function sheet(t, name, palette, top, H) {
  const p = t.plate(name, palette, 1024, H);
  return {c: canvas(p, 1024, top, 1024, H), item: {id: name, plate: name, anchor: {x: 1024, y: top, fromRight: true}}};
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

// A thin slanted or curved line as level runs of whole pixels: y = f(x), rounded, for the columns x0 to x1, `th`
// rows thick. A wire, a rail, a rope or a far road against the sky drawn so leaves no partly covered pixel (check
// M2), which a polygon thinner than a pixel and a slanted `line` do. It costs a shape a run. Over solid ground a
// thin polygon leaves no partly covered pixel either and reads smoother: use `runs` where the sky is behind. A
// line that runs down the picture more than across is steps of plumb pixels here; draw that one as a polygon.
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

// A roof seen from its side: from the eave (x0 to x1, at y0) up to the ridge at y1, which stands `in0` in from the
// left end and `in1` from the right (in0 + in1 the eave's whole length makes a gable's triangle). Toned across in
// whole columns over a key a pixel right and down, with a board along the eave. I: {key, eave, board}.
function roof(c, x0, x1, y0, y1, in0, in1, toneAt, inkOf, I) {
  const pts = [[x0, y0], [x1, y0], [x1 - in1, y1], [x0 + in0, y1]];
  if (I.key) c.poly(shift(pts, 1, -2), I.key);
  toned(c, pts, 0, x0, x1, toneAt, inkOf);
  if (I.eave) c.box(x0, y0 - 2, x1, y0 + 1, I.eave);
  if (I.board) c.box(x0, y0, x1, y0 + 1, I.board);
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
