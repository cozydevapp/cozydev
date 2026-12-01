// fyr's visits: the dolphins that leap now and then out beyond his line, the pink one, rarer (manifest.ts:19-23,
// sea.ts:203-298); his surf on a wave of his own, one round in ten (surf.ts); and the UFO that comes for him
// (ufo.ts:31-182).
//
// Lengths are scene pixels (1 pt), solar-clawd's points at s = 32 and u = 16.5. Inside a frame y runs down from its
// top; a place or an anchor is dx right of the tower's middle and y up from the horizon (stormBox, placeAt). Where
// solar-clawd's shader counts device pixels, two of them make a point here.

// solar-clawd's inks that fyr's other files have no use for (paint.ts:397-405).
const VISIT_INK = {pink: [1.0, 0.2824, 0.6902], green: [0.0, 0.6627, 0.3608], foam: [0.94, 0.97, 1.0]};

// solar-clawd's smoothstep, as its GLSL has it.
function visitStep(a, b, x) {
  const t = Math.max(0, Math.min(1, (x - a) / (b - a)));
  return t * t * (3 - 2 * t);
}

// A polygon kept inside a frame's box: cut to 0...w across and 0...h down; null when too little is left.
function inBox(points, w, h) {
  let cut = clipPolygon(points, 0, 0, 1);
  if (cut.length >= 3) cut = clipPolygon(cut, 0, w, -1);
  if (cut.length >= 3) cut = clipPolygon(cut, 1, 0, 1);
  if (cut.length >= 3) cut = clipPolygon(cut, 1, h, -1);
  return cut.length >= 3 ? cut : null;
}

// Lighthouse's sea a little under the horizon, which the splash, the key and the foam are laid over (storm.js's water).
function visitWater(e) {
  const {mix, scale, tone, night, at} = sky;
  return mix(scale(at(e, 0.64), 0.8), scale(tone(mix(INK.blue, INK.indigo, 0.5), e), 1 - 0.7 * night(e)), 0.45);
}

// --- The dolphins ------------------------------------------------------------------------------------------------

// The dolphins' events as solar-clawd's manifest has them, each with its salt, the place it had in the engine's list
// before the island was a theme, so they keep the schedule they had (manifest.ts:17-23): a dolphin in every half
// hour's slot and a pink one in half the six hours' slots, a minute each, by day, in less than 12 m/s and dry. They
// are events, counted in the 8 % the theme's events may be up: 3.3 % and 0.1 %.
function dolphinSchedules(t) {
  const when = {sun: "day", windBelow: 12, dry: true};
  t.schedule("dolphin", {salt: 7, slotSeconds: 30 * 60, chance: 1, seconds: 60, when});
  t.schedule("pinkDolphin", {salt: 8, slotSeconds: 360 * 60, chance: 0.5, seconds: 60, when});
}

// The leap (sea.ts:240-293): the dolphin's unit 0.7 s, a leap every 7 s, 1.6 s in the air over 3.4 of its units and
// 2.4 high, a splash where it leaves the water and where it goes back in. solar-clawd lays its water 0.03 of the
// window's height under the horizon; its sky unit u is a sixtieth of that height (common.ts), so that is 1.8 u, and
// Lighthouse's sky unit is fixed (R38), so the water is 1.8 u under the horizon in every window, as the sea the engine draws
// from the same unit is.
const DOLPHIN = {
  s: 0.7 * FYR.s, period: 7, air: 1.6, level: Math.round(1.8 * FYR.u),
  // The leap's box: the take-off X0 from its left, the water WY from its top; the landing 3.4 units on.
  box: {w: 176, h: 92}, x0: 50, wy: 76,
};
DOLPHIN.span = 3.4 * DOLPHIN.s;
DOLPHIN.rise = 2.4 * DOLPHIN.s;

// The dolphin's inks (sea.ts:271-290): 1 the key plate, lifted indigo over the water at 0.6; 2 blue-grey skin and 3 its
// belly, paler; 4 pink skin and 5 its belly; 6 the eye and the smile, the key's ink; 7 the paper's glint in the eye;
// 8-11 the splash's ring, foam over the water at 0.6 of four strengths as it fades; 12-15 its drops, at four.
function dolphinPalette(t) {
  const {mix, lift} = sky;
  t.palette("dolphin", sky.stops((e) => {
    const water = visitWater(e);
    const keyInk = lift(INK.indigo, e);
    const foam = lift(VISIT_INK.foam, e);
    const blue = lift(mix(INK.blue, [0.62, 0.7, 0.82], 0.55), e);
    const pink = lift(mix(VISIT_INK.pink, [1.0, 0.88, 0.92], 0.35), e);
    const belly = (skin) => mix(skin, mix(skin, [0.95, 0.95, 0.95], 0.6), 0.9);
    return [
      mix(water, keyInk, 0.6), blue, belly(blue), pink, belly(pink), keyInk, INK.cream,
      ...[1, 0.75, 0.5, 0.25].map((f) => mix(water, foam, 0.6 * f)),
      ...[1, 0.75, 0.5, 0.25].map((f) => mix(water, foam, f)),
    ];
  }));
}

// solar-clawd's limbs for the dolphin (sea.ts:226-237), in its units: [a, b, ra, rb], nose forward along x, back up
// along y. The torso, the melon of its forehead and the beak make the body; the fin on its back in two pieces; the
// flipper; the two flukes (the shader mirrors one in y).
const DOLPHIN_BODY = [
  [[0.3, 0.0], [-0.95, 0.0], 0.4, 0.11],
  [[0.5, 0.12], [0.5, 0.12], 0.4, 0.4],
  [[0.8, -0.14], [1.08, -0.15], 0.15, 0.12],
];
const DOLPHIN_FIN = [
  [[0.05, 0.3], [-0.22, 0.62], 0.17, 0.07],
  [[-0.22, 0.62], [-0.45, 0.74], 0.07, 0.025],
];
const DOLPHIN_FLIPPER = [[0.2, -0.28], [-0.12, -0.6], 0.1, 0.04];
const DOLPHIN_FLUKES = [
  [[-0.95, 0.02], [-1.32, 0.34], 0.08, 0.06],
  [[-0.95, -0.02], [-1.32, -0.34], 0.08, 0.06],
];
const limbPoints = ([a, b, ra, rb]) => limbOutline(a, b, ra, rb, 6);

// The dolphin `local` seconds into a leap (0...1.6), into a frame: the body bent along its arc, the tail beating, its
// belly paler, the key plate off register under it (solar-clawd draws it as an outline over the body, off by
// (0.1, 0.08) u; here filled under, so its outer edge shows), the eye with its glint and the smile; nothing under the
// water line. `skin` and `belly` are the palette's inks.
function drawDolphin(f, local, skin, belly) {
  const {s, air, span, rise, box, x0, wy} = DOLPHIN;
  const fr = local / air;
  const at = [x0 + span * fr, wy - 4 * fr * (1 - fr) * rise];
  const vx = span, vy = -(1 - 2 * fr) * 4 * rise;
  const n = Math.hypot(vx, vy);
  const vel = [vx / n, vy / n];
  const back = [vel[1], -vel[0]];
  const beat = Math.sin(local * 12);
  // A point of the body's units into the frame, through the bend (dolphinBend's inverse).
  const toFrame = ([bx, by], shift) => {
    const tail = 1 - visitStep(-1.3, -0.2, bx);
    const qy = by - 0.2 * bx * bx + 0.12 * beat * tail;
    return [
      at[0] + s * (bx * vel[0] + qy * back[0]) + (shift ? shift[0] : 0),
      at[1] + s * (bx * vel[1] + qy * back[1]) + (shift ? shift[1] : 0),
    ];
  };
  const above = (points) => {
    const cut = clipPolygon(points, 1, wy, -1);
    return cut.length >= 3 ? inBox(cut, box.w, box.h) : null;
  };
  const limbs = [...DOLPHIN_BODY, ...DOLPHIN_FIN, DOLPHIN_FLIPPER, ...DOLPHIN_FLUKES];
  const parts = limbs.map(limbPoints);
  // The key plate: solar-clawd's is a line 0.05 u either side of the dolphin's edge, off register by (0.1, 0.08) u.
  // An outline of the whole bent body is not a shape this format has, so the key is the body widened by that line's
  // half and laid under it off register: a dark rim all round, wider to the lower right [mitt: without the line's
  // inner half, which solar-clawd draws over the body].
  const key = [0.1 * FYR.u, 0.08 * FYR.u], grow = (0.05 * FYR.u) / s;
  for (const [a, b, ra, rb] of limbs) {
    const poly = above(limbOutline(a, b, ra + grow, rb + grow, 6).map((p) => toFrame(p, key)));
    if (poly) f.poly(poly, 1);
  }
  for (const part of parts) {
    const poly = above(part.map((p) => toFrame(p)));
    if (poly) f.poly(poly, skin);
  }
  // Its belly and the beak's underside, paler, down to the tail's root; the flipper in its skin over it.
  for (const part of DOLPHIN_BODY.map(limbPoints)) {
    const low = clipPolygon(clipPolygon(part, 1, -0.12, -1), 0, -0.8, 1);
    if (low.length < 3) continue;
    const poly = above(low.map((p) => toFrame(p)));
    if (poly) f.poly(poly, belly);
  }
  const flipper = above(limbPoints(DOLPHIN_FLIPPER).map((p) => toFrame(p)));
  if (flipper) f.poly(flipper, skin);
  // The smile, from the beak's tip curling up toward the eye (sea.ts:287-288), a stroke 2.2 pt wide.
  const smile = [];
  for (let k = 0; k <= 6; k++) {
    const a = -Math.PI + (Math.PI * k) / 6;
    const p = [1.0 + 0.33 * Math.cos(a), 0.18 + 0.33 * Math.sin(a)];
    if (p[0] > 0.76 && p[0] < 1.16 && p[1] < 0.18) smile.push(toFrame(p));
  }
  for (let k = 1; k < smile.length; k++) {
    const [a, b] = [smile[k - 1], smile[k]];
    if (a[1] < wy - 1 && b[1] < wy - 1) f.line(a[0], a[1], b[0], b[1], Math.max(1, 0.1 * s), 6);
  }
  // The eye and the paper's glint in it.
  const eye = toFrame([0.62, 0.06]);
  const glint = toFrame([0.65, 0.095]);
  const r = Math.max(0.8, 0.1 * s);
  if (eye[1] + r < wy) f.ellipse(eye[0], eye[1], r, r, 6);
  const g = Math.max(0.4, 0.035 * s);
  if (glint[1] + g < wy) f.ellipse(glint[0], glint[1], g, g, 7);
}

// One splash (sea.ts:203-221) `age` seconds after the dolphin breaks the water at x: a ring spreading flat on the
// water, its top cut off 0.4 units over the water, and eight drops thrown up and falling back, fading over 1.6 s in
// four steps of the palette.
function drawSplash(f, x, age, seed) {
  const {s, box, wy} = DOLPHIN;
  if (age < 0 || age > 1.6) return;
  const fade = 1 - age / 1.6;
  const step = Math.min(3, Math.floor((1 - fade) * 4));
  const rx = (0.3 + 1.1 * age) * s, ry = 0.25 * rx;
  const ring = [];
  for (let k = 0; k <= 16; k++) {
    const a = (2 * Math.PI * k) / 16;
    ring.push([x + rx * Math.cos(a), wy + ry * Math.sin(a)]);
  }
  for (let k = 1; k < ring.length; k++) {
    const [a, b] = [ring[k - 1], ring[k]];
    if (a[1] < wy - 0.4 * s || b[1] < wy - 0.4 * s) continue;
    const inside = (p) => p[0] > 1 && p[0] < box.w - 1 && p[1] < box.h - 1;
    if (inside(a) && inside(b)) f.line(a[0], a[1], b[0], b[1], 0.1 * FYR.u, 8 + step);
  }
  for (let i = 0; i < 8; i++) {
    const a = cozy.rand(i * 13 + seed), b = cozy.rand(i * 7 + 5 + seed);
    const dx = (a - 0.5) * 3 * s * age, dy = -(2 + 2.5 * b) * s * age + 7 * s * age * age;
    if (dy > 0) continue;
    const r = 0.13 * FYR.u;
    const p = [x + dx, wy + dy];
    if (p[0] - r > 0 && p[0] + r < box.w && p[1] - r > 0) f.ellipse(p[0], p[1], r, r, 12 + step);
  }
}

// The leaps as flipbooks: the blue dolphin and the pink one at 24 drawings a second, since the owner saw 15 a second in
// the leap (design, "Takten"), 1.6 s and an empty frame (the pink one with one more, so their loops differ, M5); and
// the splashes at 12 a second, both of them over 3.25 s and an empty frame, for both dolphins (the foam is the same).
// The variants hold each one's last frame to the end of its 7-s slot.
function dolphinLeaps(t) {
  const {box, air, x0, span} = DOLPHIN;
  const leap = (name, skin, belly, frames) => t.flipbook(name, "dolphin", box.w, box.h, frames, (k, f) => {
    if (k / 24 < air) drawDolphin(f, k / 24, skin, belly);
  }, {fps: 24});
  leap("dolphinLeap", 2, 3, 40);
  leap("pinkLeap", 4, 5, 41);
  t.flipbook("leapSplash", "dolphin", box.w, box.h, 40, (k, f) => {
    drawSplash(f, x0, k / 12, 17);
    drawSplash(f, x0 + span, k / 12 - air, 29);
  }, {fps: 12});
}

// Where a leap is (sea.ts:252-254): its arc's middle 5.4 to 6.4 tower units left of the tower (four spots), going
// right or, mirrored, left, as solar-clawd picks a side each leap; a place is the box's top left.
function dolphinPlaces(t) {
  const {box, level, wy} = DOLPHIN;
  const places = [], mirror = [];
  [5.5, 5.8, 6.1, 6.4].forEach((c, k) => {
    for (const turned of [false, true]) {
      const name = "leap" + k + (turned ? "Left" : "");
      t.place(name, stormBox(-c * FYR.s - box.w / 2, wy - level));
      places.push(name);
      if (turned) mirror.push(name);
    }
  });
  return {places, mirror};
}

// The dolphins' items: in each 7-s slot of the event a leap at one of the places, and its splashes at the same place;
// the blue one in the dolphin's event and the pink one in the pink one's.
//
// Why the leap and its splashes land together: a variants item picks its place by SlotHash.rand(n + 1), n from its
// salt, its slot and its copy (DocScene.pick), whatever its flipbooks and weights. So two items with the same salt,
// slot length, places, mirror and clock (the same event's age) pick the same place in every slot. The splash item
// names a second flipbook only because variants need two; its weight is 0, so it never shows, and only the splash
// plays. Change one item's salt, slot, places or mirror and the other's must change with it.
function keeperDolphins(t) {
  dolphinSchedules(t);
  dolphinPalette(t);
  dolphinLeaps(t);
  const {places, mirror} = dolphinPlaces(t);
  const item = (id, schedule, sprites, weights, salt) => ({
    id, schedule,
    variants: {sprites, stops: [{wind: 0, weights, none: 0}], slotSeconds: DOLPHIN.period, salt, places, mirror},
  });
  return [
    item("dolphin", "dolphin", ["dolphinLeap", "pinkLeap"], [1, 0], 70),
    item("dolphinSplash", "dolphin", ["leapSplash", "dolphinLeap"], [1, 0], 70),
    item("pinkDolphin", "pinkDolphin", ["dolphinLeap", "pinkLeap"], [0, 1], 71),
    item("pinkSplash", "pinkDolphin", ["leapSplash", "dolphinLeap"], [1, 0], 71),
  ];
}

// --- His surf ----------------------------------------------------------------------------------------------------

// The surf is his own, as his fishing is, not an event: once a quarter of an hour (Lighthouse's 90-s rounds, one in ten), by
// day, dry and out of a storm (surf.ts:11-15, 41-44), it starts his surf script [the owner, R47], and the director starts
// it only in his day, never asleep, in the dark, in a storm or while Claude waits [R49]. A share of its own, the round
// as he takes it over 900 s, of the 8 % the man's activities may take.
const SURF = {level: 0.55 * FYR.s, slot: 900};

// solar-clawd's wave (surf.ts:62-99) `t` seconds into his surf: its crest's x in tower units from the tower's middle
// and its height, and how far ahead of the crest its face is `v` of the way up.
const surfCrest = (t) => [
  -3.22 + 0.8 * visitStep(15, 30, t),
  1.2 * FYR.s * visitStep(12, 15, t) * (1 - visitStep(26, 32, t)),
];
const surfFace = (v) => 0.6 * (1 - v) * (1 - v) + 0.5 * v * v * v * v;

// Where his feet are on the wave `t` s in, carving up and down its face from 15 s (surf.ts:104-112): dx in tower
// units and y up from the horizon.
function surfRider(t) {
  const [x, h] = surfCrest(t);
  const v = 0.35 + 0.1 * Math.sin((Math.PI * Math.max(0, t - 15)) / 2.5);
  return [x + surfFace(v), -SURF.level + v * h + 0.5 * CELL];
}

// The wave's box, its crest at WAVE.cx from its left and the water WAVE.wy from its top; its twenty seconds, 12 to 32 s
// into his surf, drawn at 24 frames a second [the owner, Checkpoint C: the wave ran at too low a frame rate].
const WAVE = {w: 52, h: 58, cx: 28, wy: 40, fps: 24, from: 12, seconds: 20};

// The wave's height and how far it has broken at `t`, as its drawings take them: the height in whole scene pixels,
// so the rise and the sink draw the same body at the same height, and the break in twentieths of its 0.6.
function waveAt(t) {
  return {h: Math.round(surfCrest(t)[1]), breaking: Math.round(20 * visitStep(22, 30, t)) / 20 * 0.6};
}

// What a halftone of solar-clawd's covers for its tone (common.ts:121-129: a dot of radius pitch × sqrt(tone / π) ×
// 1.1, so 1.21 × the tone of the cell, up to all of it); cozy.screen's level is the coverage itself, so every screen
// of the wave takes its tone through this [Checkpoint B, 2026-11-09].
const solarCover = (tone) => Math.min(1, 1.21 * tone);

// The surf's inks (surf.ts:156-181): 1 the key plate, 2 the wave's blue, 3 its foam, 4 the board's key, 5 the board's
// yellow, the keeper's ink, 6 the wave's water and 7 its hollow face, a step deeper. solar-clawd screens the blue over
// whatever lies behind the wave, so its sky shows through the dots; here the wave stands on its own water, opaque
// [the owner, Checkpoint C: "man kan typ se igenom den"]: a light water, the sky at the horizon taken 0.4 toward the
// blue, so it is water and not sky, and lighter than the blue dots over it, which then read as the wave's modelling,
// light at its foot and deep at its top [the owner, Checkpoint B: "kropp 1"]. The key line's ink is the light water
// 0.3 toward the key's indigo, as faint as solar-clawd's half-covered half-pixel line reads ["kontur ja"].
function surfPalette(t) {
  const {mix, lift, dark, nightInk} = sky;
  t.palette("surf", sky.stops((e) => {
    const water = visitWater(e);
    const blue = sky.scale(lift(INK.blue, e), dark(e));
    const keyInk = lift(INK.indigo, e);
    const light = sky.scale(mix(sky.at(e, 0.62), lift(INK.blue, e), 0.4), dark(e));
    return [
      mix(light, keyInk, 0.3), blue, sky.scale(lift(VISIT_INK.foam, e), dark(e)),
      mix(water, keyInk, 0.55), nightInk(INK.yellow, e), light, mix(light, blue, 0.3),
    ];
  }));
}

// The wave's outline at height h (surf.ts:81-90): up its rounded back, over its top, the lip drooping toward the
// rocks, and down its hollow face; in the frame's scene pixels, with the lip's v.
function waveOutline(h) {
  const s = FYR.s, {cx, wy} = WAVE;
  const pt = (x, v) => [cx + x * s, wy - v * h];
  const outline = [];
  for (let k = 0; k <= 8; k++) {
    const v = k / 8;
    outline.push(pt(-0.8 * Math.sqrt(1 - v), v));
  }
  // Over the top: v = 1 − 0.8 x², until it meets the face.
  let lip = 0;
  for (let x = 0.04; x <= 0.8; x += 0.04) {
    const v = 1 - 0.8 * x * x;
    if (x >= surfFace(v)) break;
    lip = x;
    outline.push(pt(x, v));
  }
  const vLip = 1 - 0.8 * lip * lip;
  for (let k = 8; k >= 0; k--) {
    const v = (vLip * k) / 8;
    outline.push(pt(surfFace(v), v));
  }
  return outline;
}

// The wave's body at height h, into a frame (surf.ts:81-99, 156-170): its light water opaque over the water line,
// the hollow face a step deeper; the blue screened over both at solar-clawd's coverage, deeper up it and on the face;
// under the water line the blue alone on the back's outline carried on (its −0.8 √(1 − v) with v below 0, so the
// swell widens to the left as it runs out, and the face's foot straight down at 0.6), fading into the sea over 0.4 of
// its height; the foam cap over its top, solid from 0.78 of its height with its skirt from half way up; and the key
// plate's thin line along it off register, over the water only [the owner, Checkpoint B: "kropp 1, läpp 1, kontur ja,
// undersida ja"].
function drawWave(f, h) {
  if (h < 2) return;
  const {cx, wy, w} = WAVE;
  const outline = waveOutline(h);
  const pitch = Math.max(3, 0.24 * FYR.u);
  const back = clipPolygon(outline, 0, cx, -1), face = clipPolygon(outline, 0, cx, 1);
  const ramp = (to) => ({x0: cx, y0: wy, x1: cx, y1: wy - h, to});
  if (back.length >= 3) f.poly(back, 6);
  if (face.length >= 3) f.poly(face, 7);
  if (back.length >= 3) f.poly(back, 2, cozy.screen(pitch, 75, solarCover(0.3), ramp(solarCover(0.7))));
  if (face.length >= 3) f.poly(face, 2, cozy.screen(pitch, 75, solarCover(0.45), ramp(solarCover(0.85))));
  const s = FYR.s;
  const under = inBox(
    [[cx - 0.8 * s, wy], [cx + 0.6 * s, wy], [cx + 0.6 * s, wy + 0.4 * h], [cx - 0.8 * Math.sqrt(1.4) * s, wy + 0.4 * h]],
    w, WAVE.h);
  if (under) f.poly(under, 2, cozy.screen(pitch, 75, solarCover(0.3), {x0: cx, y0: wy, x1: cx, y1: wy + 0.4 * h, to: 0}));
  const top = clipPolygon(outline, 1, wy - 0.5 * h, -1);
  if (top.length >= 3) {
    f.poly(top, 3, cozy.screen(pitch, 15, 0.02, {x0: cx, y0: wy - 0.5 * h, x1: cx, y1: wy - 0.78 * h, to: 1}));
  }
  const off = 1.5;
  const keyLine = outline.filter((p, k) => k % 2 === 0 || k === outline.length - 1);
  for (let k = 1; k < keyLine.length; k++) {
    const [a, b] = [keyLine[k - 1], keyLine[k]];
    if (a[1] + off > wy - 0.5 || b[1] + off > wy - 0.5) continue;
    if (Math.max(a[0], b[0]) + off > w - 1) continue;
    f.line(a[0] + off, a[1] + off, b[0] + off, b[1] + off, 1, 1);
  }
}

// The foam down its face as it breaks from 22 s (surf.ts:166-167), over the body, at solar-clawd's coverage
// [the owner, Checkpoint B: "skum ja"]: its own flipbook, so the body's drawings are its heights alone and the rise and
// the sink share them.
function drawWaveFoam(f, h, breaking) {
  if (h < 2 || breaking < 0.03) return;
  const {cx, wy} = WAVE;
  const face = clipPolygon(waveOutline(h), 0, cx, 1);
  const pitch = Math.max(3, 0.24 * FYR.u);
  if (face.length >= 3) {
    f.poly(face, 3, cozy.screen(pitch, 15, 0.02, {x0: cx, y0: wy + 0.1 * h, x1: cx, y1: wy - 0.3 * h, to: solarCover(breaking)}));
  }
}

// His board (surf.ts:117-181): 0.8 of a tower unit long and a cell thick, yellow, its key off register under it;
// flat as he paddles, and nose down the wave's face as he rides it. It is longer than he is wide, so its box's top
// left stands BOARD.left pixels left of his left edge, on the row his feet are on, and its middle a pixel right of his.
const BOARD = {w: 28, h: 9, left: 1};
function surfBoards(t) {
  const board = (name, slope) => t.flipbook(name, "surf", BOARD.w, BOARD.h, 1, (k, f) => {
    const half = 0.4 * FYR.s - 0.5 * CELL;
    const c = [BOARD.left + HALF_MAN + 1, 0.5 * CELL + 0.5 + Math.sin(Math.atan(slope)) * half];
    const d = [Math.cos(Math.atan(slope)), Math.sin(Math.atan(slope))];
    const a = [c[0] - d[0] * half, c[1] - d[1] * half], b = [c[0] + d[0] * half, c[1] + d[1] * half];
    f.line(a[0] + 1.5, a[1] + 1.5, b[0] + 1.5, b[1] + 1.5, CELL, 4);
    f.line(a[0], a[1], b[0], b[1], CELL, 5);
  }, {fps: 1});
  board("surfBoard", 0);
  board("surfBoardRide", 0.1);
}

// The wave as two flipbooks of its twenty seconds, 12 to 32 s into his surf, at 24 frames a second: its body, which
// draws each height once and plays the rise and the sink through the same drawings, and the foam down its face as it
// breaks. Both are moved in to the rocks by a track from where it rises, as its crest rolls 0.8 of a tower unit in
// from 15 to 30 s: solar-clawd eases that roll (smoothstep), so the track has a key every 2.5 s along the ease,
// rather than one straight run that starts and stops short [the owner, Checkpoint B: "lite mer smooth"].
function surfWave(t) {
  const frames = WAVE.fps * WAVE.seconds;
  const at = (k) => waveAt(WAVE.from + k / WAVE.fps);
  // Both hold their last frame, in which the wave is gone, since the script leaves them shown until he is back at
  // his rod, and a flipbook that looped would raise a second wave [review, fix round 1].
  t.flipbook("wave", "surf", WAVE.w, WAVE.h, frames, (k, f) => drawWave(f, at(k).h), {fps: WAVE.fps, hold: true});
  t.flipbook("waveFoam", "surf", WAVE.w, WAVE.h, frames, (k, f) => drawWaveFoam(f, at(k).h, at(k).breaking), {fps: WAVE.fps, hold: true});
  const box = (x) => stormBox(x * FYR.s - WAVE.cx, WAVE.wy - SURF.level);
  const keys = [{t: 0, place: "waveOut"}];
  for (let time = 15; time <= 30; time += 2.5) {
    const name = time === 15 ? "waveOut" : time === 30 ? "waveIn" : "wave" + time;
    t.place(name, box(surfCrest(time)[0]));
    keys.push({t: time - WAVE.from, place: name});
  }
  t.track("wave", 600, keys);
}

// His surf as a script (surf.ts:117-139): from his rod down onto his board in the water by the rocks, paddling out
// past the rocks' end, turning as the wave rises behind him at 12 s, up on it from 14 s riding in toward the rocks
// and carving up and down its face, and off onto the rocks again at 30 s. He walks between places at his own pace,
// so solar-clawd's slow paddle out is a short walk with the pose held after it [mitt]; the ride is one step on a
// track through his spots on the face a second apart, so his feet follow the face as solar-clawd's rider does
// [the owner, Checkpoint B: "surfbrädan följer den på ett lite mer naturligt sätt"].
//
// The script's own clock: a step that names a place waits for him there, and while it waits the script's seconds do
// not run; what an earlier step shows plays on. So everything here is timed in the script's seconds, his walks left
// out: each step at a place begins at solar-clawd's time for that spot, and he walks there between the steps. The
// wave is shown at 12 s and plays on its own from there. His board (surf.ts:117-181) waits in the water by the rocks
// as he comes down to it, is under his feet the whole way out, up the wave's face and in (an item that follows him),
// flat as he paddles and nose down the face as he rides, and is left at the last spot as he steps off onto the rocks,
// gone once he is there. His walks make the surf some seconds longer than solar-clawd's 32.
function keeperSurf(t) {
  surfPalette(t);
  surfBoards(t);
  surfWave(t);
  const spot = (name, [dx, y]) => {
    t.place(name, placeAt(dx * FYR.s, y));
    const p = placeAt(dx * FYR.s, y);
    return {name, x: -p.x, y: p.y};
  };
  const fishAt = placeAt(-1.6 * FYR.s, 0);
  const fish = {name: "fish", x: -fishAt.x, y: fishAt.y};
  const walk = (a, b) => Math.max(Math.abs(a.x - b.x), Math.abs(a.y - b.y)) / COZY_WALK_SPEED;
  const onBoard = spot("surfBoard", [-2.35, -SURF.level + 0.5 * CELL]);
  // His spots on the face a second apart from 14 to 30 s (surfRider), the ride's keys; the first is where he paddles
  // out to and turns, the same spot as at 12 s, since the crest stands still until 15 s and the carve starts at 15.
  const RIDE = {from: 14, to: 30, every: 1};
  const rides = [];
  for (let time = RIDE.from; time <= RIDE.to; time += RIDE.every) rides.push(spot("ride" + (time - RIDE.from), surfRider(time)));
  t.path("fish", onBoard.name, "walk");
  t.path(onBoard.name, rides[0].name, "walk");
  // The keys chained by walks, so the alarm can take him to the lantern from wherever a ride is cut short.
  for (let k = 1; k < rides.length; k++) t.path(rides[k - 1].name, rides[k].name, "walk");
  t.path(rides[rides.length - 1].name, "fish", "walk");
  t.track("ride", 600, rides.map((r, k) => ({t: k * RIDE.every, place: r.name})));

  // The steps in the script's seconds: at his rod, on his board by the rocks from 0.5 s, past the rocks' end from 6,
  // turning at 12 as the wave is shown, riding the track from 14 to 30, back on the rocks from 30.2.
  const steps = [
    {place: "fish", seconds: 0.5, pose: "look", facingRight: false, show: ["boardWaiting"]},
    {place: onBoard.name, seconds: 5.5, pose: "paddle", facingRight: false, hide: ["boardWaiting"], show: ["boardUnder"]},
    {place: rides[0].name, seconds: 6, pose: "paddle", facingRight: false},
    {seconds: 2, pose: "paddle", facingRight: true, show: ["wave", "waveFoam"]},
    {ride: "ride", seconds: RIDE.to - RIDE.from, pose: "surf", facingRight: true, hide: ["boardUnder"], show: ["boardRiding"]},
  ];
  // Off onto the rocks, the board left at the last spot until he is there; the wave sinks to nothing by 32 s.
  steps.push({seconds: 0.1, pose: "stand", hide: ["boardRiding"], show: ["boardLeft"]});
  steps.push({place: "fish", seconds: 1.7, pose: "stand", facingRight: false, hide: ["boardLeft"]});
  steps.push({seconds: 1, pose: "look", facingRight: false, hide: ["wave", "waveFoam"]});
  // Its event lasts the whole round as he takes it, the script's seconds and his walks between its places, so the share
  // of the time the check counts is the share his surf takes.
  const route = [fish, onBoard, rides[0], rides[rides.length - 1], fish];
  const walks = route.slice(1).reduce((sum, p, k) => sum + walk(route[k], p), 0);
  const round = Math.ceil(steps.reduce((sum, step) => sum + step.seconds, 0) + walks);
  t.schedule("surf", {salt: 41, slotSeconds: SURF.slot, chance: 1, seconds: round, activity: true,
    when: {sun: "day", dry: true, windBelow: 9}});
  t.script("surf", steps, {schedules: ["surf"]});
  // His board: waiting by the rocks, under him flat, under him nose down, and left at the last spot. A board's box has
  // its top left BOARD.left left of his left edge, on his feet's row: its own places beside his, or his live spot.
  const boardAt = (spot) => {
    t.place(spot.name + "Board", {x: -spot.x + BOARD.left, y: spot.y, fromRight: true});
    return spot.name + "Board";
  };
  return [
    {id: "wave", sprite: "wave", track: "wave", hidden: true},
    {id: "waveFoam", sprite: "waveFoam", track: "wave", hidden: true},
    {id: "boardWaiting", sprite: "surfBoard", at: boardAt(onBoard), hidden: true},
    {id: "boardUnder", sprite: "surfBoard", hidden: true, followsMan: true, anchor: {x: -BOARD.left, y: 0}},
    {id: "boardRiding", sprite: "surfBoardRide", hidden: true, followsMan: true, anchor: {x: -BOARD.left, y: 0}},
    {id: "boardLeft", sprite: "surfBoardRide", at: boardAt(rides[rides.length - 1]), hidden: true},
  ];
}

// --- The UFO -----------------------------------------------------------------------------------------------------

// Its visits (ufo.ts:31-50): seven slots in ten, one a day's hour and a half and one a night's half hour, 31.5 s from
// the saucer gliding in to it gone. Events, in the 8 %: 0.4 % and 1.2 %. It takes him where he is, as solar-clawd's
// does at night [R49]: its items stand by him (`byMan`), over the place he stands at or walks to as it comes, and its
// hidden step waits until he is at rest there, on the rocks, on the gallery or in his hammock. solar-clawd puts a
// day's visit off until he fishes; here it comes in his day wherever he is [mitt]. The day's kind is solar-clawd's
// name, which the sheet forces.
const UFO = {s: FYR.s, px: 0.5 * FYR.s, hover: 2.6 * FYR.s, seconds: 31.5};

// The saucer's place at `age` s into a visit, as dx and y up from its hover over his feet (ufo.ts:83-102): gliding in
// from high over him to the right, easing in sideways and quick down at first; hovering with a bob; up and away to the
// left, quicker and quicker. solar-clawd starts it a tower unit over its window's top, 2.1 units right of the tower,
// and ends it as far to the left. A frame cannot know the window's height, so it starts and ends as high as a
// flipbook's box lets it (1024 pt with the saucer in it), over the top of any window up to about 1 900 pt tall where
// it hovers on the gallery, and its sideways path is solar-clawd's as seen from his rod (3.7 units right of him to
// 0.5 left) wherever he is [mitt]. The bob is solar-clawd's 0.06 units at its 1.7 a second, here over 3.75 s, so the
// flipbooks that hold it loop on it [mitt].
const UFO_RISE = 960;
const UFO_SIDE = {from: 3.7 * FYR.s, to: -0.5 * FYR.s};
function ufoBob(age) {
  return 0.06 * FYR.s * Math.sin((2 * Math.PI * (age - 10)) / 3.75);
}
function ufoTilt(age) {
  return 0.03 * Math.sin((2 * Math.PI * (age - 10)) / 3.75 + 1);
}
function ufoAt(age) {
  const hover = [0, ufoBob(age)];
  const start = [UFO_SIDE.from, UFO_RISE];
  const end = [UFO_SIDE.to, UFO_RISE];
  if (age < 4) {
    const u = age / 4;
    const mx = visitStep(0, 1, u), my = 1 - (1 - u) * (1 - u);
    return [start[0] + (hover[0] - start[0]) * mx, start[1] + (hover[1] - start[1]) * my];
  }
  if (age > 27.5) {
    const u = (age - 27.5) / 4;
    return [hover[0] + (end[0] - hover[0]) * u * u * u, hover[1] + (end[1] - hover[1]) * u * u];
  }
  return hover;
}

// The UFO's inks (ufo.ts:126-160): 1 the key, 2 steel, 3 steel toward indigo, 4 the dome's glass, 5 the paper,
// 6 yellow and 7 pink lights, 8 the hatch's dark, 9 the beam's green, 10 the beam's key.
function ufoPalette(t) {
  const {mix, lift, tone, scale} = sky;
  t.palette("ufo", sky.stops((e) => {
    const steel = mix([0.82, 0.84, 0.9], INK.blue, 0.15);
    return [
      lift(INK.indigo, e), lift(steel, e), lift(mix(steel, INK.indigo, 0.45), e), lift(mix(INK.blue, INK.cream, 0.45), e),
      lift(mix(mix(INK.blue, INK.cream, 0.45), INK.cream, 0.7), e), INK.yellow, lift(VISIT_INK.pink, e),
      scale(tone(INK.indigo, e), 0.55), lift(VISIT_INK.green, e), mix(visitWater(e), lift(INK.indigo, e), 0.5),
    ];
  }));
}

// The saucer into a frame, its middle at c (ufo.ts:126-160), tilted by `tilt`: the dome's glass with the paper's
// highlight screened over its upper left, the steel hull screened darker toward its underside, the hatch open under
// it (0...1), five lights on its rim (`lit` says which), and the key plate off register.
function drawSaucer(f, c, tilt, lit, hatch) {
  const px = UFO.px;
  const co = Math.cos(tilt), si = Math.sin(tilt);
  const at = ([x, y]) => [c[0] + co * x - si * y, c[1] + si * x + co * y];
  const hull = [], dome = [];
  for (let k = 0; k < 16; k++) {
    const a = (2 * Math.PI * k) / 16;
    hull.push([3.6 * px * Math.cos(a), 0.95 * px * Math.sin(a)]);
  }
  // The dome: the circle over the line 0.3 px over its middle.
  const cut = -0.3 * px, dc = -0.55 * px, dr = 1.55 * px;
  const half = Math.acos((dc - cut) / dr);
  for (let k = 0; k <= 8; k++) {
    const a = -half + (2 * half * k) / 8;
    dome.push([dr * Math.sin(a), dc - dr * Math.cos(a)]);
  }
  const pitch = Math.max(3, 0.24 * FYR.u);
  const d = dome.map(at), h = hull.map(at);
  f.poly(d, 4);
  f.poly(d, 5, cozy.screen(pitch, 15, 1, {x0: c[0] - px, y0: c[1] - 2 * px, x1: c[0] + 0.6 * px, y1: c[1], to: 0}));
  f.poly(h, 2);
  f.poly(h, 3, cozy.screen(pitch, 45, 0.02, {x0: c[0], y0: c[1] - 0.3 * px, x1: c[0], y1: c[1] + 0.95 * px, to: 0.58}));
  if (hatch > 0.02) {
    const [hx, hy] = at([0, 0.62 * px]);
    f.ellipse(hx, hy, 0.9 * hatch * px, 0.22 * hatch * px + 0.2, 8);
  }
  for (let j = 0; j < 5; j++) {
    const [lx, ly] = at([(j - 2) * 1.25 * px, 0.25 * px]);
    f.ellipse(lx, ly, 0.3 * px, 0.3 * px, lit(j) ? 6 : 7);
  }
  // The key plate: a dark line round the hull and over the dome, 0.12 px wide, off register by (0.12, 0.1) px, drawn
  // last as solar-clawd's is (ufo.ts:155-158). Each line is one polygon, a ring: its outer edge out, its inner edge
  // back, which the plate's nonzero fill leaves open in the middle; the hull's ring meets itself at its right end.
  const shift = [0.12 * px, 0.1 * px], w = 0.06 * px;
  const off = (p) => {
    const [x, y] = at(p);
    return [x + shift[0], y + shift[1]];
  };
  const hullRing = [];
  for (let k = 0; k <= 16; k++) {
    const a = (2 * Math.PI * k) / 16;
    hullRing.push(off([(3.6 * px + w) * Math.cos(a), (0.95 * px + w) * Math.sin(a)]));
  }
  for (let k = 16; k >= 0; k--) {
    const a = (2 * Math.PI * k) / 16;
    hullRing.push(off([(3.6 * px - w) * Math.cos(a), (0.95 * px - w) * Math.sin(a)]));
  }
  f.poly(hullRing, 1);
  const domeRing = [];
  for (let k = 0; k <= 8; k++) {
    const a = -half + (2 * half * k) / 8;
    domeRing.push(off([(dr + w) * Math.sin(a), dc - (dr + w) * Math.cos(a)]));
  }
  for (let k = 8; k >= 0; k--) {
    const a = -half + (2 * half * k) / 8;
    domeRing.push(off([(dr - w) * Math.sin(a), dc - (dr - w) * Math.cos(a)]));
  }
  f.poly(domeRing, 1);
}

// The UFO's flipbooks: a box round the saucer's path, its hover point HX, HY from the box's left and top; each drawn
// at the ages its frames stand for. The lights alternate while it waits and run round four times a second while he
// is inside, with a wobble now and then (ufo.ts:143-152).
const SAUCER = {left: 62, right: 62, up: 38, down: 20};
function ufoBook(t, name, from, seconds, fps, box) {
  const frames = Math.round(seconds * fps);
  t.flipbook(name, "ufo", box.w, box.h, frames, (k, f) => {
    const age = from + k / fps;
    const [x, y] = ufoAt(age);
    const inside = age >= 10 && age < 25;
    const shake = inside ? Math.pow(Math.max(0, Math.sin((2 * Math.PI * (age - 10)) / 3.75)), 12) : 0;
    const tilt = ufoTilt(age) + 0.12 * shake * Math.sin(15 * age);
    const hatch = visitStep(24.6, 25, age) * (1 - visitStep(26.3, 26.8, age));
    const lit = inside ? (j) => Math.floor(age * 4) % 5 === j : (j) => j % 2 === 0;
    drawSaucer(f, [box.hx + x, box.hy - y], tilt, lit, hatch);
  }, {fps});
  return frames;
}

// A box from dx0 to dx1 and y0 to y1 of the saucer's middle from its hover, room for the saucer round it.
function ufoBox(dx0, dx1, y0, y1) {
  const w = Math.ceil(dx1 - dx0 + SAUCER.left + SAUCER.right), h = Math.ceil(y1 - y0 + SAUCER.up + SAUCER.down);
  return {w, h, hx: SAUCER.left - dx0, hy: SAUCER.up + y1};
}

// The beam (ufo.ts:104-124): green screened, 0.3 tower units wide under the saucer to 0.75 at his feet, fading out at
// them, brighter down its middle, its sides in the key plate off register; coming on from 4 to 5 s and going off from
// 10 to 11. It is drawn under him, so he shows in it, and stays where the saucer hovers.
const BEAM = {top: 0.3 * FYR.s, bottom: (2.6 + 0.2) * FYR.s};
function ufoBeams(t, gallery) {
  const w = Math.ceil(1.6 * FYR.s), h = Math.ceil(BEAM.bottom - BEAM.top) + 2;
  const mid = w / 2;
  const pitch = Math.max(3, 0.24 * FYR.u);
  // `cut`, a box {x0, x1, top, bottom} in the frame, is left out: the lantern's head standing in front of the beam.
  const draw = (f, fade, cut) => {
    if (fade < 0.03) return;
    const width = (v) => (0.3 + 0.45 * v) * FYR.s;
    const y = (v) => v * (h - 2);
    const cutAt = 0.85;
    const put = (points, screen) => {
      if (!cut) {
        f.poly(points, 9, screen);
        return;
      }
      const band = clipBand(points, 1, cut.top, cut.bottom);
      const pieces = [clipPolygon(points, 1, cut.top, -1), clipPolygon(points, 1, cut.bottom, 1)];
      if (band) pieces.push(clipPolygon(band, 0, cut.x0, -1), clipPolygon(band, 0, cut.x1, 1));
      for (const piece of pieces) if (piece.length >= 3) f.poly(piece, 9, screen);
    };
    for (const side of [-1, 1]) {
      const body = [[mid, 0], [mid + side * width(0), 0], [mid + side * width(cutAt), y(cutAt)], [mid, y(cutAt)]];
      put(body, cozy.screen(pitch, 75, 0.65 * 0.9 * fade, {x0: mid, y0: 0, x1: mid + side * width(0.5), y1: 0, to: 0.3 * 0.9 * fade}));
      const foot = [[mid, y(cutAt)], [mid + side * width(cutAt), y(cutAt)], [mid + side * width(1), y(1)], [mid, y(1)]];
      put(foot, cozy.screen(pitch, 75, 0.45 * 0.9 * fade, {x0: mid, y0: y(cutAt), x1: mid, y1: y(1), to: 0}));
      // The key's line down the side, above the head where it stands in front.
      const off = 1.5;
      const end = cut ? Math.min(y(cutAt), cut.top) : y(cutAt);
      const at = (yy) => mid + side * width(yy / (h - 2)) + off;
      if (end > 1) f.line(at(0), off, at(end), end + off, 1, 10);
    }
  };
  // Held on its last frame: the lift step after it waits for him to come to rest, and the beam must not switch on
  // again every second meanwhile.
  t.flipbook("beamOn", "ufo", w, h, 6, (k, f) => draw(f, visitStep(4, 5, 4 + (k + 0.5) / 6)), {fps: 6, hold: true});
  t.flipbook("beamFull", "ufo", w, h, 1, (k, f) => draw(f, 1), {fps: 1});
  t.flipbook("beamOff", "ufo", w, h, 6, (k, f) => draw(f, 1 - visitStep(10, 11, 10 + (k + 0.5) / 6)), {fps: 6});
  // On the gallery the lantern's head stands in front of the beam, as solar-clawd draws it (ufo.ts:108, the beam not
  // drawn where isLanternHead is): the beam and saucer are in the props layer over the lighthouse, so for each of his
  // places on or by the gallery a beam of its own leaves out the head's box (the room, roof and cowl, ±16 pt of the
  // tower's middle, from the deck's slab to 30 pt over the deck), as it stands from there. These come on and go off
  // whole, without the fade [mitt].
  const head = {x0: -16, x1: 16, y0: FYR.DECK - 6, y1: FYR.DECK + 30};
  const books = new Map();
  for (const spot of gallery) {
    const key = Math.round(spot.dx) + "," + Math.round(spot.feet);
    if (!books.has(key)) {
      const name = "beamHead" + books.size;
      const top = spot.feet + UFO.hover - BEAM.top;
      const cut = {x0: mid + head.x0 - spot.dx, x1: mid + head.x1 - spot.dx, top: top - head.y1, bottom: top - head.y0};
      t.flipbook(name, "ufo", w, h, 1, (k, f) => draw(f, 1, cut), {fps: 1});
      books.set(key, name);
    }
    spot.book = books.get(key);
  }
  return {w, h};
}

// The visit put together: the schedules, the flipbooks and their anchors, and the script that takes him up. It comes
// to him where he is; he goes on as he was while it glides in, stands as its beam comes on at 4 s, and rises up the
// beam from 5 to 10 s, eased, as solar-clawd lifts him (ufo.ts:119), in `flail`, one arm up and his legs kicking, as
// if he is taken [the storm pass: `blown` became the hang from the railing's post, so the lift left it]. He rises until his cap meets the hull's underside (0.95 px under the
// saucer's middle, drawSaucer): the saucer is drawn under him (the props layer is behind his own), so lifted further
// he would stand in front of it.
// From 10 s he is out of sight inside; the hatch opens at 24.6 s and from 25 s he comes down to where he stood by
// 26.1 s (ufo.ts:121), eased onto his feet, and stands [the owner: no teleport]; the saucer leaves from 27.5 s. The klump
// stays on the ground where he stood. If he is on his way somewhere as it comes, it glides to where he is going and the
// lift waits for him there.
const UFO_LIFT = Math.round(UFO.hover - 0.95 * UFO.px - MAN.h);
function keeperUfo(t, parts) {
  const when = (sun) => ({sun});
  t.schedule("abduction", {salt: 53, slotSeconds: 5400, chance: 0.7, seconds: UFO.seconds, when: when("day")});
  t.schedule("abduction-night", {salt: 54, slotSeconds: 1800, chance: 0.7, seconds: UFO.seconds, when: when("night")});
  ufoPalette(t);
  const startDx = UFO_SIDE.from, endDx = UFO_SIDE.to, high = UFO_RISE;
  const bob = 0.06 * FYR.s + 1;
  const books = [
    {id: "ufoInA", from: 0, seconds: 2, fps: 24, box: ufoBox(Math.min(0, ufoAt(2)[0]), startDx, -bob, high)},
    {id: "ufoInB", from: 2, seconds: 2, fps: 24, box: ufoBox(0, ufoAt(2)[0], -bob, ufoAt(2)[1])},
    {id: "ufoHover", from: 4, seconds: 6, fps: 8, box: ufoBox(0, 0, -bob, bob)},
    {id: "ufoInside", from: 10, seconds: 7.5, fps: 8, box: ufoBox(0, 0, -bob, bob)},
    {id: "ufoHatch", from: 24.6, seconds: 3, fps: 8, box: ufoBox(0, 0, -bob, bob)},
    {id: "ufoOutA", from: 27.5, seconds: 2, fps: 24, box: ufoBox(ufoAt(29.5)[0], 0, -bob, ufoAt(29.5)[1])},
    {id: "ufoOutB", from: 29.5, seconds: 2, fps: 24, box: ufoBox(endDx, ufoAt(29.5)[0], -bob, high)},
  ];
  // The saucer hovers 2.6 units over his feet's middle; an anchor by the man is from his left edge and his feet, y up.
  const by = (dx, y) => ({x: Math.round(HALF_MAN + dx), y: Math.round(y)});
  const items = books.map((b) => {
    ufoBook(t, b.id, b.from, b.seconds, b.fps, b.box);
    return {id: b.id, sprite: b.id, hidden: true, byMan: true, anchor: by(-b.box.hx, UFO.hover + b.box.hy)};
  });
  // His places on and by the gallery, where the lantern's head stands in front of the beam: his middle's dx from the
  // tower's middle and his feet up from the horizon, as routine.js and storm.js lay them.
  const radius = parts.deckHalf - HALF_MAN;
  const gallery = [
    {place: "hatch", dx: 0, feet: parts.deck},
    {place: "galleryLeft", dx: -radius, feet: parts.deck}, {place: "galleryRight", dx: radius, feet: parts.deck},
    {place: "lamp", dx: -radius, feet: parts.deck}, {place: "watch", dx: radius * Math.sin(1.25), feet: parts.deck},
  ];
  const beam = ufoBeams(t, gallery);
  const beamAnchor = by(-beam.w / 2, UFO.hover - BEAM.top);
  const elsewhere = gallery.map((g) => "not-by:" + g.place);
  for (const id of ["beamOn", "beamFull", "beamOff"]) {
    items.unshift({id, sprite: id, hidden: true, byMan: true, anchor: beamAnchor, when: elsewhere});
  }
  const heads = gallery.map((g) => {
    items.unshift({id: "beamAt-" + g.place, sprite: g.book, hidden: true, byMan: true, anchor: beamAnchor, when: ["by:" + g.place]});
    return "beamAt-" + g.place;
  });
  t.script("abduction", [
    {seconds: 2, show: ["ufoInA"]},
    {seconds: 2, hide: ["ufoInA"], show: ["ufoInB"]},
    {seconds: 1, pose: "stand", hide: ["ufoInB"], show: ["ufoHover", "beamOn", ...heads]},
    {seconds: 5, pose: "flail", lift: {from: 0, to: UFO_LIFT}, hide: ["beamOn"], show: ["beamFull"]},
    {seconds: 1, hidden: true, hide: ["ufoHover", "beamFull"], show: ["ufoInside", "beamOff"]},
    {seconds: 13.6, hidden: true, hide: ["beamOff", ...heads]},
    {seconds: 0.4, hidden: true, hide: ["ufoInside"], show: ["ufoHatch"]},
    {seconds: 1.1, pose: "flail", lift: {from: UFO_LIFT, to: 0}},
    {seconds: 1.4, pose: "stand"},
    {seconds: 2, pose: "look", hide: ["ufoHatch"], show: ["ufoOutA"]},
    {seconds: 2, pose: "look", hide: ["ufoOutA"], show: ["ufoOutB"]},
  ], {schedules: ["abduction", "abduction-night"]});
  return items;
}

// Lighthouse's visits: the dolphins out at sea, then his surf and the UFO, each in the props layer, the dolphins under the
// storm's sea (there is no storm when they leap), the surf's wave and board and the UFO over the rest of it.
function keeperVisits(t, parts) {
  return {sea: keeperDolphins(t), surf: keeperSurf(t), ufo: keeperUfo(t, parts)};
}
