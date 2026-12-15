// The sky: the gap's sky in the crowns, its stars, the moon in its phase and place, the meteors that cross the gap,
// and the moon's light in the wood.
//
// The sky shows only through the gap (`GAP`, `gapIn` in wood.js), high over the lantern in the strip's right 150 pt.
// The stars, the moon and the meteors are lifts laid before the crowns, so the boughs round the gap cut them as they
// pass behind; they raise the sky's own tone toward its third ink, their white, and need no surface of their own. The
// moon is eight parts, one a phase, drawn at the gap's middle and moved there by the moon's bearing and height, so it
// stands where the real one does while it is in the gap's span; the lit limb is the northern sky's (no number says
// which hemisphere the Mac is in). Its light in the wood is a lift of its own after the stone and the frost, following
// `moonlight`, so a new moon or a clouded one leaves the lantern alone to light the wood (C4).

// ---- the sky -------------------------------------------------------------------------------------------------------
// 2: the gap's sky, a still in single points over the gap and a margin the crowns cover: an even night blue in a fine
// scatter, a little uneven, as thin high haze is.
function drawSky(g, S) {
  g.toneStill("sky", {}, (f) => {
    const b = PLACE.gap;
    eachCellIn(f, b.x0 - 14, b.x1 + 14, b.u0 - 14, b.u1 + 14, (i, j, x, u) => {
      if (gapIn(x, u) > 1.4) return;
      f.tone(i, j, { surface: S.sky, tone: clamp(0.12 + 0.025 * fbm(x / 23 + 4, u / 17) + 0.015 * fbm(x / 6, u / 5), 0, 1) });
    });
  });
}

// 3: the stars in the gap, a lift still while it is dark: a few dozen of them, most faint, two bright ones with a
// point of glow round them; they go behind cloud.
const STARS = (() => {
  const r = mulberry(53), out = [], b = PLACE.gap;
  while (out.length < 28) {
    const x = b.x0 + r() * (b.x1 - b.x0), u = b.u0 + r() * (b.u1 - b.u0), m = r();
    if (gapIn(x, u) > 1.05) continue;
    out.push({ x, u, tone: m > 0.93 ? 0.88 : m > 0.72 ? 0.72 : 0.56 + 0.1 * r() });
  }
  return out;
})();
function drawStars(g, S) {
  g.toneStill("stars", { lift: true }, (f) => {
    for (const s of STARS) {
      const i = Math.floor(s.x / f.cell.width), j = Math.floor((HEIGHT - s.u) / f.cell.height);
      f.tone(i, j, { tone: s.tone });
      if (s.tone < 0.8) continue;
      for (const [di, dj] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) f.tone(i + di, j + dj, { tone: 0.12 });
    }
  }).when("dark").follows({ what: "lift", of: "cover", line: [[0, 1], [0.3, 0.9], [0.6, 0.25], [0.85, 0]], inertia: 20 });
}

// ---- the moon ------------------------------------------------------------------------------------------------------
// Drawn at the gap's middle, 12 pt across, and moved by its follows.
const MOON = { x: GAP.x, u: GAP.u, r: 6.2 };
// The maria as the northern sky sees them, [x, y, radius] in the moon's radii, y up: Imbrium, Serenitatis,
// Tranquillitatis, Crisium, Procellarum, Nubium, Fecunditatis; and Tycho, the bright crater low on its face.
const MARIA = [[-0.35, 0.4, 0.32], [0.22, 0.36, 0.2], [0.32, 0.04, 0.22], [0.72, 0.26, 0.12], [-0.55, -0.08, 0.34],
  [-0.15, -0.46, 0.18], [0.55, -0.22, 0.15]];
const TYCHO = [-0.12, -0.72, 0.12];
// Where the moon is moved to: its bearing across the gap's span, left to right as the northern sky turns, at the span's
// ends wholly behind the crowns; its height up the gap, at 0° under its foot and at 60° near its top. A part's shift is
// in the theme's cells (2 pt), a row's down the canvas.
const MOON_SPAN = 56;
const MOON_COLUMN = [[-MOON_SPAN, -23], [MOON_SPAN, 23]];
const MOON_ROW = [[0, 26], [60, -14]];
// The phase picks one of the eight parts, k/8 of the turn from new to new, each over the sixteenth either side of it;
// the last sixteenth is the new moon again.
const MOON_PICK = [[0, 0], [0.875, 7], [0.9375, 7], [0.94, 0], [1, 0]];

// The moon's lift at (dx, dy), in its radii from its middle, y up, in part k: its lit face, the maria darker, the
// terminator soft; at a crescent the earthshine on its dark side; and round it a faint glow by its lit share.
function moonLift(k, dx, dy) {
  const r = MOON.r, d = Math.hypot(dx, dy);
  const share = (1 - Math.cos(k / 8 * TAU)) / 2;
  if (d > 1) {
    const halo = 0.11 * share * Math.exp(-(d - 1) * r / 4.5);
    return halo;
  }
  const edge = smooth(1 + 0.5 / r, 1 - 0.5 / r, d);
  if (k === 0) return 0;
  const c = Math.cos(k / 8 * TAU), s = Math.sqrt(Math.max(0, 1 - dy * dy));
  const lit = k <= 4 ? smooth(c * s - 0.14, c * s + 0.14, dx) : smooth(c * s - 0.14, c * s + 0.14, -dx);
  let maria = 0;
  for (const [mx, my, mr] of MARIA) maria = Math.max(maria, smooth(mr, mr * 0.45, Math.hypot(dx - mx, dy - my)));
  const tycho = smooth(TYCHO[2], 0, Math.hypot(dx - TYCHO[0], dy - TYCHO[1]));
  const face = 0.98 - 0.26 * maria + 0.1 * tycho;
  const earth = k === 1 || k === 7 ? 0.07 : k === 2 || k === 6 ? 0.03 : 0;
  return edge * (lit * face + (1 - lit) * earth);
}

// 4: the moon, eight parts, one shown by the phase, moved by its bearing and height, paling behind cloud, and shown at
// night while it stands within the gap's span (C13).
function drawMoon(g, S) {
  g.toneParts("moon", 8, { lift: true }, (f, k) => {
    eachCellIn(f, MOON.x - MOON.r - 14, MOON.x + MOON.r + 14, MOON.u - MOON.r - 14, MOON.u + MOON.r + 14, (i, j, x, u) => {
      const tone = moonLift(k, (x - MOON.x) / MOON.r, (u - MOON.u) / MOON.r);
      if (tone >= 0.01) f.tone(i, j, { tone: clamp(tone, 0, 1) });
    });
  }).when("!day", "in:moonBearing:-" + MOON_SPAN + ":" + MOON_SPAN, "in:moonElevation:0:90")
    .follows({ what: "pick", of: "moonPhase", line: MOON_PICK, inertia: 0 })
    .follows({ what: "column", of: "moonBearing", line: MOON_COLUMN, inertia: 4 })
    .follows({ what: "row", of: "moonElevation", line: MOON_ROW, inertia: 4 })
    .follows({ what: "lift", of: "cover", line: [[0, 1], [0.4, 0.95], [0.8, 0.3], [1, 0]], inertia: 20 });
}

// ---- the meteors ---------------------------------------------------------------------------------------------------
// A meteor crosses the gap in half a second: its head brightening and fading as it burns, a short train behind it, gone
// in the last frames. Three ways across, one for each third of the moon's bearing, so the way changes through the
// night (a clip cannot pick among variants by itself).
const METEOR_SECONDS = 0.5, METEOR_EVERY = 1, METEOR_TRAIN = 13;
const METEORS = [
  { name: "meteor-a", from: [214, 598], to: [176, 554], when: "in:moonBearing:-180:-60" },
  { name: "meteor-b", from: [170, 596], to: [205, 550], when: "in:moonBearing:-59.99:59.99" },
  { name: "meteor-c", from: [223, 584], to: [166, 566], when: "in:moonBearing:60:180" },
];
function drawMeteors(g, S) {
  const frames = METEOR_SECONDS * 24 / METEOR_EVERY;
  for (const m of METEORS) {
    g.toneClip(m.name, { seconds: METEOR_SECONDS, every: METEOR_EVERY, lift: true }, (f, k) => {
      // The head runs the way in the first nine tenths; it flares and dies as it goes.
      const t = Math.min(1, k / (frames * 0.85));
      const burn = Math.pow(Math.sin(Math.PI * Math.min(1, (k + 1) / (frames + 1))), 0.6);
      const dx = m.to[0] - m.from[0], du = m.to[1] - m.from[1], len = Math.hypot(dx, du);
      const hx = m.from[0] + dx * t, hu = m.from[1] + du * t;
      const laid = new Map();
      for (let s = 0; s <= Math.min(METEOR_TRAIN, len * t); s += 0.4) {
        const x = hx - dx / len * s, u = hu - du / len * s;
        const i = Math.floor(x / f.cell.width), j = Math.floor((HEIGHT - u) / f.cell.height);
        const tone = 0.85 * burn * Math.pow(1 - s / METEOR_TRAIN, 1.6);
        const key = i * 4096 + j;
        if (tone >= 0.03 && (laid.get(key) || 0) < tone) laid.set(key, tone);
      }
      for (const [key, tone] of laid) f.tone(Math.floor(key / 4096), key % 4096, { tone });
    }).on("meteor", { finishes: true }).when("!day", m.when);
  }
}

// ---- the moonlight -------------------------------------------------------------------------------------------------
// 14: the moon's light in the wood, a lift still after the stone and the frost (but not on its needles) and before
// the spirits: a shaft slanting down from the gap through the mist onto the stone, its light broken into patches by
// the boughs; on the stems' sides turned to the gap, the stone's faces turned up, the moss and the floor, in dapples;
// faint everywhere else on the stems, none toward the text, and little under the lantern, whose warm light keeps its
// own place there. It follows `moonlight`, so a new moon, a low one or cloud leaves it out.
const SHAFT = { a: [196, 530], b: [112, 18], w0: 22, w1: 78 };
const MOONWARD = norm([0.3, 0.85, 0.42]);
function shaftAt(x, u) {
  const [ax, au] = SHAFT.a, dx = SHAFT.b[0] - ax, du = SHAFT.b[1] - au, n = dx * dx + du * du;
  const t = ((x - ax) * dx + (u - au) * du) / n;
  if (t < -0.1 || t > 1.1) return 0;
  const off = Math.abs((x - ax) * du - (u - au) * dx) / Math.sqrt(n);
  const w = mix(SHAFT.w0, SHAFT.w1, clamp(t, 0, 1));
  return smooth(w, w * 0.45, off) * smooth(-0.1, 0.05, t) * (0.75 + 0.25 * fbm(off / 9 + 2, t * 6));
}
// The boughs' pattern on a surface, 0…1: patches long along a stem, wide on the ground.
const dapple = (x, u, sx, su) => smooth(0.3, 0.62, vnoise(x / sx + 13, u / su + 5));
// What the lantern's light holds: near its glass, its climb up the two stems beside it and its pool on the floor.
function lanternKeeps(x, u) {
  const glass = smooth(16, 48, Math.hypot(x - LANTERN.x, u - PLACE.fire.u));
  const pool = 1 - 0.75 * smooth(POOL.left - 8, POOL.left + 6, x) * smooth(40, 22, u);
  return glass * pool;
}
function moonlightAt(x, u) {
  const shaft = shaftAt(x, u);
  const keep = lanternKeeps(x, u) * smooth(24, 70, x);
  if (keep <= 0) return 0;
  // The stone and its moss: its faces turned up and toward the gap.
  if (stoneIn(x, u) < 1) {
    if (u < STONE.foot - 4) return 0;
    const b = STONE, dx = (x - b.x) / b.rx, du = Math.max(0, (u - b.foot) / b.h);
    const nz = Math.sqrt(Math.max(0, 1 - Math.min(1, dx * dx * 0.8 + du * du * 0.9)));
    const n = norm([dx * 1.1, 0.3 + du * 1.4, nz * 0.8]);
    const facing = Math.max(0, n[0] * MOONWARD[0] + n[1] * MOONWARD[1] + n[2] * MOONWARD[2]);
    return keep * 0.28 * Math.pow(facing, 1.3) * dapple(x, u, 9, 6) * mix(0.35, 1, shaft);
  }
  // The near stem and the stems: the side turned to the gap.
  const near = stemAt(NEAR, x, u);
  const stems = near ? [[NEAR, near]] : STEMS.map((s) => [s, stemAt(s, x, u)]).filter(([, at]) => at);
  if (stems.length) {
    const [, at] = stems[stems.length - 1];
    const round = Math.sqrt(Math.max(0, 1 - at.across * at.across));
    const facing = Math.max(0, at.across * 0.72 + round * 0.55);
    const high = smooth(470, 380, u);
    return keep * high * (near ? 0.12 : 0.3) * Math.pow(facing, 1.5) * dapple(x, u, 3.5, 18) * mix(0.4, 1, shaft);
  }
  // The floor's moss.
  if (u < 100 && floorCover(x, u) > 0.3) return keep * 0.24 * dapple(x, u, 13, 3.5) * mix(0.3, 1, shaft);
  // The mist between the stems: the shaft alone, faint.
  if (u < 420) return keep * 0.07 * shaft;
  return 0;
}
function drawMoonlight(g, S) {
  g.toneStill("moonlight", { lift: true }, (f) => {
    // The frost's needles keep their own tone, cold white and warmed on the lantern's side, crisp on the moonlit stone:
    // a lift would carry the warm ones to the cold white and the cold ones into the stone's moonlit dots.
    const needles = new Set();
    for (const n of frostNeedles(f)) for (const [i, j] of n.cells) needles.add(i * 4096 + j);
    eachCell(f, (i, j, x, u) => {
      if (needles.has(i * 4096 + j)) return;
      const tone = moonlightAt(x, u);
      if (tone >= 0.012) f.tone(i, j, { tone: clamp(tone, 0, 1) });
    });
  }).when("!day").follows({ what: "lift", of: "moonlight", line: [[0, 0], [0.5, 0.85], [1, 1]], inertia: 3 });
}
