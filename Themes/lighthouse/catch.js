// fyr's catch and grill (catch.ts): the context window as the keeper's catch, a fish for every tenth of it hung on a
// line from a ring in the tower's wall to the top of his hammock's post; landing a new one at his rod, swinging it
// on his rod's line in an arc in front of the tower to its slot on the line, and casting again; and the grill he
// lights while the conversation compacts, its stones, pit, embers, fire and smoke, two of his fish charring on its
// grate and their bones in the embers after. Confetti is the engine's.
//
// Lengths are fyr's at s = 32, in scene pixels (1 pt). A point here is written as fyr's are, dx right of the
// tower's middle and y up from the horizon; inside a plate or a frame y runs down from its top. His rod, the landing
// and the tongs are drawn round the placeholder man's hands as the engine draws him now; they follow him when his
// design changes.

// The line: a ring in the tower's wall 0.47 s out and 2.2 s up, the post's top 0.13 s over where the hammock is
// tied (catch.ts:55-56), sagging as solar-clawd's does with five fish on it (catch.ts:57-62). solar-clawd's sag
// grows a little with every fish (1 to 3.5 pt at the middle); here it is the middle of that, since the count lays
// its fish on a straight line, and the line runs straight from the first slot to the last so each fish's loop
// starts on it.
const LINE_FISH = 5;
// The slots, ten filling the line from a little out from the tower to short of the post (catch.ts:67-69).
const SLOT_FIRST = 0.6, SLOT_GAP = 0.137;
// A fish hung on the line: 0.2 s long, a loop of 0.05 s above its mouth (catch.ts:45-51, 110).
const FISH_LONG = 0.2, FISH_HANG = 0.05;
// The line's fish swing with the wind, more the harder it blows (catch.ts:106, 0.15 × (0.5 + wind / 10) rad):
// solar-clawd's swing is continuous in the wind, four bands are its steps, each at a wind inside it, and each band's
// frames (8, 9, 10 and 11, the plan's) loop on the clock in their own length, so no two loop alike side by side
// (M5). solar-clawd's swing is sin(1.3 t), a period of 2π / 1.3 ≈ 4.8 s; at SWAY_FPS the four loop in 4.1, 4.6,
// 5.1 and 5.6 s round it, none of them another loop of the props layer (the snore's 4 and 3.5 s). solar-clawd
// gives each fish its own phase (+ its slot); a count's copies share one frame, so here they swing together.
const SWAY_FPS = 1.95;
const WIND_BANDS = [
  {when: ["windBelow:4"], wind: 2, frames: 8},
  {when: ["windAtLeast:4", "windBelow:9"], wind: 6.5, frames: 9},
  {when: ["windAtLeast:9", "windBelow:14"], wind: 11.5, frames: 10},
  {when: ["windAtLeast:14"], wind: 17, frames: 11},
];
// The catch's steps (catch.ts:314-316): landing a fish, swinging it to the line, casting again.
const LAND_S = 2.5, SWING_S = 1.5, CAST_S = 1.0;
// The grill's: lighting it, then at least this long burning (catch.ts:317-318); the embers' 3 s are the engine's.
const LIGHT_S = 2.0, GRILL_BURN_MIN_S = 8.0;
// Where the sky stands behind the line, the rod's line and the grill, down the default window (the horizon at 0.62).
const CATCH_SKY = {line: 0.53, rod: 0.58, grill: 0.61};

// fyr's fish as a cartoon draws one (catch.ts:16-21): a plump body tapering to the tail, and the tail forked in two,
// from its mouth at (0, 0) down its length along y, in units of its length, x across. Each part is one of
// solar-clawd's limbs, a capsule tapering from one circle to another, here as the hull of its two circles: the body
// from 0.19 down (0.17 across) to 0.7 (0.05), each half of the tail from (0.02, 0.68) to (0.17, 0.97), 0.065 to
// 0.035. solar-clawd melts the three into one with a smooth union; three overlapping polygons in one ink draw the
// same fish but for the little fillet where the tail meets the body. `n` points round each circle: a fish is a few
// points long, so ten round the body and six round each half of the tail are as round as the grid shows.
function limbOutline(a, b, ra, rb, n) {
  const points = [];
  for (let k = 0; k < n; k++) {
    const q = (2 * Math.PI * k) / n;
    points.push([a[0] + ra * Math.cos(q), a[1] + ra * Math.sin(q)]);
    points.push([b[0] + rb * Math.cos(q), b[1] + rb * Math.sin(q)]);
  }
  // The convex hull, by the monotone chain.
  points.sort((p, q) => p[0] - q[0] || p[1] - q[1]);
  const cross = (o, p, q) => (p[0] - o[0]) * (q[1] - o[1]) - (p[1] - o[1]) * (q[0] - o[0]);
  const half = (list) => {
    const out = [];
    for (const point of list) {
      while (out.length >= 2 && cross(out[out.length - 2], out[out.length - 1], point) <= 0) out.pop();
      out.push(point);
    }
    out.pop();
    return out;
  };
  return half(points).concat(half(points.slice().reverse()));
}
const FISH_PARTS = [
  limbOutline([0, 0.19], [0, 0.7], 0.17, 0.05, 10),
  limbOutline([0.02, 0.68], [0.17, 0.97], 0.065, 0.035, 6),
  limbOutline([-0.02, 0.68], [-0.17, 0.97], 0.065, 0.035, 6),
];
// The glint of the paper down its flank, from 0.3 to 0.48 of its length 0.08 left of its spine, and its eye 0.05 right
// of it at 0.17 (catch.ts:39-40).
const FISH_GLINT = [[-0.08, 0.3], [-0.08, 0.48]];
const FISH_EYE = [0.05, 0.17];

// A point of the scene in a box whose top left is bx right of the tower's middle and by up from the horizon, and
// that box's anchor.
function catchBox(bx, by) {
  return {
    at: (dx, y) => [dx - bx, by - y],
    anchor: {x: Math.round(FYR.R - bx), y: Math.round(by), fromRight: true},
  };
}

// A fish into a plate or frame, as solar-clawd inks one (catch.ts:29-40): its mouth at `mouth` (the box's pixels, y
// down), hanging down its length `long`, turned `angle` off straight down; under it the key plate off register by
// `off` pixels (solar-clawd's floor(0.4 cell) device pixels, 1.5 pt), its body, the glint of the paper down its flank
// and its eye. `inks` names the key, the body, the glint and the eye; one left out is not drawn. solar-clawd draws
// the glint 0.7 device pixels wide and the eye a dot of half a device pixel's radius; on the 1-pt grid the glint is a
// stroke half a point wide and the eye a dot of half a point's radius, each covering part of a pixel, so that what
// shows of them is their share of it.
function drawFish(f, mouth, angle, long, inks, off) {
  const shift = off === undefined ? 1.5 : off;
  const c = Math.cos(angle), s = Math.sin(angle);
  const at = (u, v) => [mouth[0] + c * u * long - s * v * long, mouth[1] + s * u * long + c * v * long];
  const parts = FISH_PARTS.map((part) => part.map(([u, v]) => at(u, v)));
  if (inks.key) for (const part of parts) f.poly(part.map(([x, y]) => [x + shift, y + shift]), inks.key);
  if (inks.body) for (const part of parts) f.poly(part, inks.body);
  if (inks.glint) {
    // A stroke half a point wide: a thin quad along the flank.
    const [a, b] = FISH_GLINT.map(([u, v]) => at(u, v));
    const dx = b[0] - a[0], dy = b[1] - a[1], n = Math.hypot(dx, dy) || 1;
    const w = 0.25, nx = (-dy / n) * w, ny = (dx / n) * w;
    f.poly([[a[0] + nx, a[1] + ny], [b[0] + nx, b[1] + ny], [b[0] - nx, b[1] - ny], [a[0] - nx, a[1] - ny]], inks.glint);
  }
  if (inks.eye) {
    const [ex, ey] = at(...FISH_EYE);
    f.ellipse(ex, ey, 0.5, 0.5, inks.eye);
  }
}

// A quadratic Bézier's point at u.
function bezier(a, b, c, u) {
  const m = (p, q, t) => [p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t];
  return m(m(a, b, u), m(b, c, u), u);
}

function catchPalettes(t) {
  const {mix, scale, tone, lift, nightInk, dark, at} = sky;
  const pink = [1.0, 0.2824, 0.6902];
  const wood = mix(INK.orange, INK.indigo, 0.35);
  // The key plate's ink over the sky at v, at `share` (common.ts:335), fading with the night as the lighthouse's.
  const key = (e, v, share) => mix(at(e, v), scale(lift(INK.indigo, e), dark(e)), share * (1 - sky.night(e)));
  const fishBody = (e) => lift(mix(INK.blue, INK.cream, 0.7), e);
  const iron = (e) => scale(tone(INK.indigo, e), 0.55);
  // The catch: 1 the line's cream at 0.7 over the sky (catch.ts:91), 2 the key at 0.5, 3 a fish's pale blue, 4 its
  // eye, 5 its glint, 6 the paper's cream (the bead, a fish's loop, the bob's underside), 7 the rod's wood, 8 the
  // bob's red, 9 a drop off the tail, 10 the rod's line at 0.55 over the sky (keeper.ts:210).
  t.palette("catch", sky.stops((e) => [
    mix(at(e, CATCH_SKY.line), nightInk(INK.cream, e), 0.7),
    key(e, CATCH_SKY.line, 0.5),
    fishBody(e),
    lift(INK.indigo, e),
    mix(INK.cream, fishBody(e), 0.3),
    nightInk(INK.cream, e),
    nightInk(wood, e),
    nightInk(mix(pink, INK.orange, 0.45), e),
    lift(mix(INK.blue, INK.cream, 0.85), e),
    mix(at(e, CATCH_SKY.rod), nightInk(INK.cream, e), 0.55),
  ]));
  // The grill, standing on the rocks: 1 a stone's top, the indigo paled with cream, 2 its underside, screened toward
  // the key (catch.ts:190), 3 a stone's key over the rock at 0.6, 4 the pit's dark at 0.9 over the rock, 5 the
  // embers' orange, 6 a spark's yellow, 7 a spark's pink, 8 the grate's iron, paled (catch.ts:234), 9 the bones'
  // cream, 10 the tongs' iron, as dark as the pit (catch.ts:173), 11 a raw fish, 12-14 a fish charring, light to dark,
  // 15 a fish's key over the rock at 0.45 (catch.ts:31), 16 its eye, 17 its glint (catch.ts:38-39).
  t.palette("grill", sky.stops((e) => {
    const sky0 = at(e, CATCH_SKY.grill);
    const rock = mix(sky0, mix(scale(tone([0.42, 0.4, 0.55], e), dark(e)), sky0, 0.3), 0.95);
    const stone = lift(mix(INK.indigo, INK.cream, 0.62), e);
    return [
      stone,
      mix(stone, lift(INK.indigo, e), 0.55),
      mix(rock, lift(INK.indigo, e), 0.6),
      mix(rock, iron(e), 0.9),
      INK.orange,
      INK.yellow,
      pink,
      nightInk(mix(INK.indigo, INK.cream, 0.35), e),
      nightInk(INK.cream, e),
      iron(e),
      fishBody(e),
      mix(fishBody(e), iron(e), 0.3),
      mix(fishBody(e), iron(e), 0.45),
      mix(fishBody(e), iron(e), 0.6),
      mix(rock, lift(INK.indigo, e), 0.45),
      lift(INK.indigo, e),
      mix(INK.cream, fishBody(e), 0.3),
    ];
  }));
}

// The line, its fish and the catch. `rod` is his feet's middle at his rod, dx right of the tower's middle and y up
// from the horizon (feetAt).
function keeperCatchLine(t, parts, rod) {
  const rodSpot = rod[0];
  const {s} = FYR;
  const c = CELL;
  // The line's ends and its sag, y up (catch.ts:55-62).
  const a = [0.47 * s, 2.2 * s];
  const b = [parts.hammock.postX, parts.hammock.postTop + 0.13 * s];
  const sagAt = (x) => {
    const f = Math.max(0, Math.min(1, (x - a[0]) / (b[0] - a[0])));
    return a[1] + (b[1] - a[1]) * f - 4 * (0.03 + 0.008 * LINE_FISH) * s * f * (1 - f);
  };
  const slotX = (i) => (SLOT_FIRST + SLOT_GAP * i) * s;
  // Each fish hangs from a whole scene pixel: the first slot's and the last's on the sag, the ones between on the
  // straight line between them, as the count lays them.
  const first = [Math.round(slotX(0)), Math.round(sagAt(slotX(0)))];
  const last = [Math.round(slotX(9)), Math.round(sagAt(slotX(9)))];
  const hangAt = (i) => [first[0] + ((last[0] - first[0]) * i) / 9, first[1] + ((last[1] - first[1]) * i) / 9];

  // The line, a 1-pt line of the cream from the ring to the post, the ring in the key's ink in the tower's wall, and
  // a bead of the cream halfway, where the fifth fish hangs up to, the key a pixel off register under it
  // (catch.ts:88-97).
  const LB = catchBox(Math.floor(a[0]) - 3, Math.ceil(a[1]) + 3);
  const lineW = Math.ceil(b[0]) + 4 - (Math.floor(a[0]) - 3), lineH = Math.ceil(a[1]) + 3 - (Math.floor(b[1]) - 4);
  const line = t.plate("line", "catch", lineW, lineH);
  const ring = LB.at(...a), p0 = LB.at(...first), p9 = LB.at(...last), post = LB.at(...b);
  line.line(...ring, ...p0, 1, 1);
  line.line(...p0, ...p9, 1, 1);
  line.line(...p9, ...post, 1, 1);
  line.ellipse(...ring, 1, 1, 2);
  const mid = (slotX(4) + slotX(5)) / 2;
  const f = (mid - first[0]) / (last[0] - first[0]);
  const bead = LB.at(mid, first[1] + (last[1] - first[1]) * f);
  // On the 1-pt grid Lighthouse's 1.2-pt bead melts into the line's cream; a half point larger, its key in the indigo
  // itself rather than at half over the sky, it reads apart as solar-clawd's does at half points [mitt, compare].
  const r = Math.max(1.2, 0.3 * c) + 0.5;
  line.ellipse(bead[0] + 1, bead[1] + 1, r, r, 4);
  line.ellipse(bead[0], bead[1], r, r, 6);

  // A fish on the line, hung from (FX, FY) in its frame: a loop of the cream from the line down to its mouth, the
  // fish under it, swinging `angle`. Its frame's top left stands at its slot's place; ten of them, from the post end
  // (the first to be caught) to the tower end (the newest, catch.ts:100).
  const FW = 14, FH = 14, FX = 7, FY = 2;
  const long = FISH_LONG * s, hang = FISH_HANG * s;
  const hung = (fr, angle) => {
    const cs = Math.cos(angle), sn = Math.sin(angle);
    const along = (v) => [FX - sn * v, FY + cs * v];
    fr.line(...along(-0.6), ...along(hang + 0.04 * s), 1, 6);
    drawFish(fr, along(hang), angle, long, {key: 2, body: 3, glint: 5, eye: 4});
  };
  const bands = WIND_BANDS.map((band, k) => {
    const swing = 0.15 * (0.5 + band.wind / 10);
    t.flipbook("fish" + k, "catch", FW, FH, band.frames, (i, fr) => hung(fr, swing * Math.sin((2 * Math.PI * i) / band.frames)), {fps: SWAY_FPS});
    return {id: "fish" + k, sprite: "fish" + k, when: band.when, count: {signal: "contextTenths", from: "slotLast", to: "slotFirst"}};
  });
  const slotPlace = (p) => ({x: Math.round(FYR.R - (p[0] - FX)), y: Math.round(p[1] + FY), fromRight: true});
  t.place("slotFirst", slotPlace(first));
  t.place("slotLast", slotPlace(last));

  // His rod (keeper.ts:194-215): a stick of wood held in both his hands as he fishes, where his sheet holds them,
  // his line from its tip to the bob in the water, the bob red over cream; every few seconds, now and then, a fish
  // tugs the bob under, or the rod gives a little jig. He faces the sea, left. While he is away from his rod it leans
  // on the rocks, its line reeled up and the bob hanging under its tip (keeper.ts:202-207, ufo.ts:319-322).
  //
  // The rod lies along the line through his back and front hands in `fish` frame 0, its butt ROD_BUTT behind the
  // front hand where the back hand has it, its tip ROD_LONG out from the front hand. An angle here is the rod's over
  // the water's level, 0 out to sea (left, as he faces), 90 straight up and past it behind him. In the cast's and the
  // bite's frames his back hand comes nearer his front one, so the butt ends ROD_BUTT_NEAR behind it there and does
  // not poke out through him [Checkpoint A's board].
  const ROD_LONG = 42, ROD_BUTT = 7, ROD_BUTT_NEAR = 3;
  const hand = manAt(rod, "fish", 0, "front", false);
  const backHand = manAt(rod, "fish", 0, "back", false);
  const REST = (Math.atan2(hand[1] - backHand[1], backHand[0] - hand[0]) * 180) / Math.PI;
  const along = (deg) => [-Math.cos((deg * Math.PI) / 180), Math.sin((deg * Math.PI) / 180)];
  const rodEnds = (at, deg, butt) => {
    const u = along(deg);
    return {butt: [at[0] - butt * u[0], at[1] - butt * u[1]], tip: [at[0] + ROD_LONG * u[0], at[1] + ROD_LONG * u[1]]};
  };
  const tipRest = rodEnds(hand, REST, ROD_BUTT).tip;
  const bobRest = [tipRest[0] - 0.1 * s, -0.3 * s];
  // Reeled up, the bob hangs this far under the rod's tip.
  const BOB_HUNG = 12;
  const hungFrom = (tip) => [tip[0], tip[1] - BOB_HUNG];
  const bobRadius = Math.max(1.5, 0.5 * c);
  const bobInk = (fr, at, radius) => {
    fr.ellipse(at[0], at[1], radius, radius, 6);
    const top = [];
    for (let k = 0; k <= 8; k++) {
      const q = Math.PI + (Math.PI * k) / 8;
      top.push([at[0] + radius * Math.cos(q), at[1] + radius * Math.sin(q)]);
    }
    fr.poly(top, 8);
  };
  const rodWidth = Math.max(1.5, 0.3 * c);
  // One drawing of the rod: `rodState` says where the front hand is, the rod's angle and how far its butt reaches
  // behind the hand; where the bob is, how far a fish has it under (0 to 1: lower and showing less of itself, as
  // solar-clawd fades it by 0.6, catch.ts:214), and a ring spreading on the water where it landed (0 to 1, or none).
  const rodState = (at, deg, butt, extra) => Object.assign({hand: at, deg, butt, bob: bobRest, under: 0, ring: -1}, extra);
  const rodPoints = (st) => {
    const {butt, tip} = rodEnds(st.hand, st.deg, st.butt);
    const bob = st.bob && [st.bob[0], st.bob[1] - 3 * st.under];
    return {butt, tip, bob};
  };
  // The ring: a short dash of the paper's cream either side of where the bob lands, spreading, and two drops thrown
  // up at first.
  const RING_REACH = 10;
  const ringInk = (fr, B, ring) => {
    const reach = 3 + 7 * ring;
    const [x, y] = B.at(bobRest[0], bobRest[1] - 1);
    fr.box(Math.round(x - reach - 2), Math.round(y), 3, 1, 6);
    fr.box(Math.round(x + reach), Math.round(y), 3, 1, 6);
    if (ring < 0.4) {
      fr.box(Math.round(x - 2), Math.round(y - 5 - 6 * ring), 1, 1, 6);
      fr.box(Math.round(x + 2), Math.round(y - 6 - 4 * ring), 1, 1, 6);
    }
  };
  const rodAt = (fr, B, st) => {
    const {butt, tip, bob} = rodPoints(st);
    if (bob) fr.line(...B.at(...tip), ...B.at(...bob), 1, 10);
    fr.line(...B.at(...butt), ...B.at(...tip), rodWidth, 7);
    if (bob) bobInk(fr, B.at(...bob), bobRadius * (1 - 0.4 * st.under));
    if (st.ring >= 0 && st.ring < 1) ringInk(fr, B, st.ring);
  };
  // A box round every drawing of a flipbook: room for the rod, the bob and the ring, `pad` scene pixels clear.
  const rodBox = (states, pad) => {
    let x0 = Infinity, x1 = -Infinity, y0 = Infinity, y1 = -Infinity;
    const take = (p, r) => {
      x0 = Math.min(x0, p[0] - r); x1 = Math.max(x1, p[0] + r);
      y0 = Math.min(y0, p[1] - r); y1 = Math.max(y1, p[1] + r);
    };
    for (const st of states) {
      const {butt, tip, bob} = rodPoints(st);
      take(butt, rodWidth);
      take(tip, rodWidth);
      if (bob) take(bob, bobRadius);
      if (st.ring >= 0) take(bobRest, RING_REACH + 6);
    }
    const left = Math.floor(x0) - pad, top = Math.ceil(y1) + pad;
    return {box: catchBox(left, top), w: Math.ceil(x1) + pad - left, h: top - (Math.floor(y0) - pad)};
  };
  // A flipbook of rod drawings, one state a frame, in its own box.
  const rodBook = (name, states, fps, hold) => {
    const {box, w, h} = rodBox(states, 3);
    t.flipbook(name, "catch", w, h, states.length, (i, fr) => rodAt(fr, box, states[i]), hold ? {fps, hold: true} : {fps});
    return box;
  };
  // Piecewise linear through keys [[t, v], ...].
  const keyed = (keys, u) => {
    if (u <= keys[0][0]) return keys[0][1];
    for (let k = 1; k < keys.length; k++) {
      if (u <= keys[k][0]) return keys[k - 1][1] + ((keys[k][1] - keys[k - 1][1]) * (u - keys[k - 1][0])) / (keys[k][0] - keys[k - 1][0]);
    }
    return keys[keys.length - 1][1];
  };
  const clamp01 = (v) => Math.max(0, Math.min(1, v));
  const mixP = (p, q, k) => [p[0] + (q[0] - p[0]) * k, p[1] + (q[1] - p[1]) * k];

  // At rest, and its small moves: a fish tugging the bob under, the tip pulled down a little after it; and a jig,
  // the tip up ROD_JIG degrees and down again twice, the bob moving a pixel.
  const TUG_FPS = 10, TUG_FRAMES = 13, JIG_FPS = 8, ROD_JIG = 5;
  const JIG = [0, 1, 0, 1, 0, 0];
  const restStates = [rodState(hand, REST, ROD_BUTT)];
  const tugStates = [];
  for (let i = 0; i < TUG_FRAMES; i++) {
    const since = i / TUG_FPS;
    const tug = smoothstep(0, 0.15, since) * smoothstep(1.2, 0.7, since);
    tugStates.push(rodState(hand, REST - 4 * tug, ROD_BUTT, {under: tug}));
  }
  const jigStates = JIG.map((w) => rodState(hand, REST + ROD_JIG * w, ROD_BUTT, {bob: [bobRest[0] + w, bobRest[1]]}));
  // The three share one box, as one item's variants do.
  const {box: RB, w: RW, h: RH} = rodBox([...restStates, ...tugStates, ...jigStates], 3);
  t.flipbook("rodStill", "catch", RW, RH, 1, (i, fr) => rodAt(fr, RB, restStates[0]), {fps: 1});
  t.flipbook("rodTug", "catch", RW, RH, TUG_FRAMES, (i, fr) => rodAt(fr, RB, tugStates[i]), {fps: TUG_FPS});
  // A variant plays once a slot and is held on its last frame; the jig says so itself, so it is not taken for a loop.
  t.flipbook("rodJig", "catch", RW, RH, JIG.length, (i, fr) => rodAt(fr, RB, jigStates[i]), {fps: JIG_FPS, hold: true});
  // Laid on the rocks, its bob hanging under its tip.
  const laidFrom = [rodSpot - 0.45 * s, 0], laidTo = [rodSpot - 1.0 * s, 0.95 * s];
  const LD = catchBox(Math.floor(laidTo[0]) - 3, Math.ceil(laidTo[1]) + 3);
  const laid = t.plate("rodLaid", "catch", Math.ceil(laidFrom[0]) + 3 - (Math.floor(laidTo[0]) - 3), Math.ceil(laidTo[1]) + 6);
  const laidBob = hungFrom(laidTo);
  laid.line(...LD.at(...laidTo), ...LD.at(...laidBob), 1, 10);
  laid.line(...LD.at(...laidFrom), ...LD.at(...laidTo), rodWidth, 7);
  bobInk(laid, LD.at(...laidBob), bobRadius);

  // Fishing's three moves, each a script a key of his day starts and a flipbook the script shows, 24 drawings
  // a second and held on the last: the frame he shows changes only on a drawing, so the rod stays in his hand.
  // The frames he shows through each, with how many drawings each is held.
  const ROD_FPS = 24;
  const framesOf = (holds) => holds.flatMap((n, frame) => Array(n).fill(frame));
  // Casting as he comes to his rod: through `cast` 0–3, held 0.5, 0.375, 0.375 and 0.5 s. Each frame of his carries
  // the rod to where that frame's move ends, so the rod is at the end of a swing as he shows the frame that makes it:
  // lifted from rest to 82° as he takes it up, back over his shoulder to 128°, thrown forward to 18° as he steps,
  // and back to rest as he follows through. The board had each angle on the first drawing of the frame after,
  // which drew the rod behind him through his body as he threw. The bob, lifted from under the tip, trails behind
  // it, flies from where the tip is at 1.0 s in an arc and lands at its place at 1.625 s with a ring.
  const CAST_HOLDS = [12, 9, 9, 12];
  const castFrames = framesOf(CAST_HOLDS);
  const castAt = (i) => {
    const q = i / ROD_FPS;
    const at = manAt(rod, "cast", castFrames[i], "front", false);
    const deg = keyed([[0, REST], [0.375, 82], [0.75, 128], [1.125, 18], [1.625, REST]], q);
    return {q, at, deg, tip: rodEnds(at, deg, ROD_BUTT_NEAR).tip};
  };
  const flight = castAt(ROD_FPS * 1.0).tip;
  const castStates = castFrames.map((frame, i) => {
    const {q, at, deg, tip} = castAt(i);
    let bob, ring = -1;
    if (q < 1.0) {
      const k = clamp01((q - 0.375) / 0.375);
      bob = [tip[0] + 5 * k, tip[1] - BOB_HUNG + 4 * k];
    } else if (q < 1.625) {
      const start = [flight[0], flight[1] - 4];
      bob = bezier(start, [(start[0] + bobRest[0]) / 2, Math.max(start[1], bobRest[1]) + 14], bobRest, (q - 1.0) / 0.625);
    } else {
      bob = bobRest;
      ring = 0.1;
    }
    return rodState(at, deg, ROD_BUTT_NEAR, {bob, ring});
  });
  const CA = rodBook("castAgain", castStates, ROD_FPS, true);
  // A bite: the bob dips twice and goes under by 0.625 s while he stands as he fishes; then through `bite` 0–3,
  // held 0.375, 0.25, 1.0 and 0.625 s, the tip pulled down after it, struck up 18° too late, the bob jumping 9 pt out
  // of the water and falling back with a ring, and the rod sinking back to rest.
  const BITE_HOLDS = [15, 9, 6, 24, 15];
  const biteStates = framesOf(BITE_HOLDS).map((step, i) => {
    const q = i / ROD_FPS;
    const at = step === 0 ? hand : manAt(rod, "bite", step - 1, "front", false);
    const butt = step === 0 ? ROD_BUTT : ROD_BUTT_NEAR;
    const deg = keyed([[0, REST], [0.625, REST], [0.75, REST - 5], [1.0, REST - 5], [1.125, REST + 18], [1.25, REST + 16],
      [2.25, REST + 4], [2.875, REST]], q);
    let under = 0, bob = bobRest, ring = -1;
    if (q < 0.125 || (q >= 0.25 && q < 0.375)) under = 0.5;
    else if (q >= 0.5 && q < 1.125) under = 1;
    else if (q >= 1.125 && q < 1.5) {
      const v = (q - 1.125) / 0.375;
      bob = [bobRest[0] + 2 * v, bobRest[1] + 9 * Math.sin(Math.PI * v)];
    } else if (q >= 1.5 && q < 2.1) ring = (q - 1.5) / 0.6;
    return rodState(at, deg, butt, {bob, under, ring});
  });
  const BI = rodBook("biting", biteStates, ROD_FPS, true);
  // Reeling in before he goes: the bob drawn in to the rocks and lifted to hang under the tip, where the cast and
  // the laid rod take it up.
  const REEL_FRAMES = 30;
  const rock = [bobRest[0] + 16, bobRest[1] + 2];
  const reelStates = [];
  for (let i = 0; i < REEL_FRAMES; i++) {
    const q = i / ROD_FPS;
    const {tip} = rodEnds(hand, REST, ROD_BUTT);
    const bob = q < 0.75 ? mixP(bobRest, rock, q / 0.75) : mixP(rock, hungFrom(tip), clamp01((q - 0.75) / 0.375));
    reelStates.push(rodState(hand, REST, ROD_BUTT, {bob}));
  }
  const RL = rodBook("reeling", reelStates, ROD_FPS, true);

  // Landing a fish (catch.ts:120-153): his rod bent over the water as he pulls, from fishing (0) to fully bent (1)
  // over the first second, the line taut, the fish on it wriggling and jerking the rod's tip, three drops shaken off
  // its tail falling back to the sea. Its frames play from the step that shows it, at 12 a second for its 2.5 s. He
  // holds it up in his front hand as he lands it, higher than he fished, and the rod's tip starts where it was.
  const LAND_FPS = 24;
  const landHand = manAt(rod, "land", 0, "front", false);
  const bendRest = [(landHand[0] + tipRest[0]) / 2, (landHand[1] + tipRest[1]) / 2];
  const landAt = (u) => {
    const pull = smoothstep(0, 1, u);
    const jerk = Math.sin(u * 20) * pull;
    const mixP = (p, q, k) => [p[0] + (q[0] - p[0]) * k, p[1] + (q[1] - p[1]) * k];
    const bend = mixP(bendRest, [landHand[0] - 0.35 * s, landHand[1] + 0.85 * s], pull);
    const tip = mixP(tipRest, [landHand[0] - 0.8 * s, landHand[1] + 0.5 * s - 0.03 * s * jerk], pull);
    const mouth = mixP([tip[0] - 0.1 * s, -0.3 * s], [tip[0], 0.45 * s], pull);
    return {pull, jerk, bend, tip, mouth};
  };
  const LBX = catchBox(Math.floor(bobRest[0]) - 8, Math.ceil(tipRest[1]) + 4);
  const landW = Math.ceil(Math.max(hand[0], landHand[0])) + 4 - (Math.floor(bobRest[0]) - 8), landH = Math.ceil(tipRest[1]) + 4 + Math.ceil(0.3 * s + long + 12);
  t.flipbook("landing", "catch", landW, landH, Math.round(LAND_S * LAND_FPS), (i, fr) => {
    const u = i / LAND_FPS;
    const {jerk, bend, tip, mouth} = landAt(u);
    fr.line(...LBX.at(...tip), ...LBX.at(...mouth), 1, 10);
    let last = landHand;
    for (let k = 1; k <= 6; k++) {
      const next = bezier(landHand, bend, tip, k / 6);
      fr.line(...LBX.at(...last), ...LBX.at(...next), rodWidth, 7);
      last = next;
    }
    const angle = 0.45 * jerk;
    drawFish(fr, LBX.at(...mouth), angle, long, {key: 2, body: 3, glint: 5, eye: 4});
    // Three drops, each falling from its tail, smaller as it goes (solar-clawd fades them, catch.ts:149).
    const tail = [mouth[0] - Math.sin(angle) * long, mouth[1] - Math.cos(angle) * long];
    for (let k = 0; k < 3; k++) {
      const q = (u * 2.5 + k / 3) % 1;
      const drop = [tail[0] + (cozy.rand(k * 7 + 3) - 0.5) * 0.18 * s, tail[1] - (0.02 + 0.3 * q) * s];
      const radius = Math.max(0.7, 0.04 * s) * (1 - 0.6 * q);
      fr.ellipse(...LBX.at(...drop), radius, radius, 9);
    }
  }, {fps: LAND_FPS});

  // Swinging it to the line (catch.ts:347-380): his rod's tip from bent over the water up over his head, round his
  // hand, and the fish on the end of its line flying in a high arc in front of the tower down to the slot of the
  // newest fish, which is a slot of its own for each count, so one flipbook a count, shown while the context holds
  // that many tenths. The fish hangs there once the arc is done: the cast's step shows the line's fish.
  // Drawn at the scene's rate, a drawing every tick, so the fish flies a little further each tick than a pixel
  // only where the arc is steepest and is never held over a tick; the frame cap of 1536 pays for it.
  const SWING_FPS = 24;
  const bent = [-0.8 * s, 0.5 * s], up = [0.5 * s, 1.1 * s], straight = [-s, 0.85 * s];
  const angleOf = (v) => Math.atan2(v[1], v[0]);
  // The rod's tip from `from` round the hand `at` to `to`: he swings it from his landing hand and casts it from his
  // fishing one.
  const tipOf = (at, from, to, u) => {
    const ang = angleOf(from) + (angleOf(to) - angleOf(from)) * u;
    const len = Math.hypot(...from) + (Math.hypot(...to) - Math.hypot(...from)) * u;
    return [at[0] + len * Math.cos(ang), at[1] + len * Math.sin(ang)];
  };
  const start = [landHand[0] + bent[0], 0.45 * s];
  const SB = catchBox(Math.floor(bobRest[0]) - 8, Math.ceil(Math.max(start[1], hangAt(0)[1]) + 4 * s) + 8);
  const swingW = Math.ceil(hangAt(9)[0]) + FW + 8 - (Math.floor(bobRest[0]) - 8);
  const swingH = Math.ceil(Math.max(start[1], hangAt(0)[1]) + 4 * s) + 8 - (Math.floor(bobRest[1]) - 8);
  const swings = [];
  for (let n = 1; n <= 10; n++) {
    const slot = hangAt(10 - n);
    const end = [slot[0], slot[1] - hang];
    const top = [(start[0] + end[0]) / 2, Math.max(start[1], end[1]) + 4 * s];
    t.flipbook("swing" + n, "catch", swingW, swingH, Math.round(SWING_S * SWING_FPS), (i, fr) => {
      const u = smoothstep(0, 1, i / SWING_FPS / SWING_S);
      const tip = tipOf(landHand, bent, up, u);
      const fly = bezier(start, top, end, u);
      fr.line(...SB.at(...tip), ...SB.at(...fly), 1, 10);
      fr.line(...SB.at(...landHand), ...SB.at(...tip), rodWidth, 7);
      drawFish(fr, SB.at(...fly), 2 * Math.sin(Math.PI * u) * (1 - u), long, {key: 2, body: 3, glint: 5, eye: 4});
    }, {fps: SWING_FPS});
    swings.push({id: "swing" + n, sprite: "swing" + n, anchor: SB.anchor, when: ["tenths:" + n], hidden: true});
  }

  // Casting again (catch.ts:347-375): the rod in both hands from over his head down to fishing, the bob flying from
  // its tip out to the water. solar-clawd's bob flies back from the slot; here it comes from the tip, so one cast
  // serves every count.
  const CAST_FPS = 24;
  const water = bobRest;
  const upDeg = (Math.atan2(up[1], -up[0]) * 180) / Math.PI;
  const tipUp = rodEnds(hand, upDeg, ROD_BUTT).tip;
  const lob = [(tipUp[0] + water[0]) / 2, tipUp[1] + s];
  const catchCast = [];
  for (let i = 0; i < Math.round(CAST_S * CAST_FPS); i++) {
    const u = smoothstep(0, 1, i / CAST_FPS / CAST_S);
    catchCast.push(rodState(hand, upDeg + (REST - upDeg) * u, ROD_BUTT, {bob: bezier(tipUp, lob, water, u)}));
  }
  const CB = rodBook("cast", catchCast, CAST_FPS, false);

  // The catch: at his rod, wherever he was (a step that names a place waits for him there), facing the sea; the new
  // fish is kept off the line (its count holds back its newest) until the cast's step shows the line's fish.
  const fishIds = bands.map((band) => band.id);
  const swingIds = swings.map((sw) => sw.id);
  const rodHand = {place: "fish", facingRight: false};
  t.script("catch", [
    {seconds: LAND_S, ...rodHand, pose: "land", show: ["landing"], hide: ["rod"]},
    {seconds: SWING_S, ...rodHand, pose: "land", show: swingIds, hide: ["landing"]},
    {seconds: CAST_S, ...rodHand, pose: "fish", show: ["cast"].concat(fishIds), hide: swingIds},
  ]);

  // Fishing's scripts, started by keys of his day and of the full moon's night (routine.js), at his rod facing the
  // sea. Each first step puts its flipbook in his hands in place of the rod; the script's end gives the rod back.
  // A step in `fish` holds the frame the key in charge holds, the stance of the pass. A catch cuts in on any of them.
  const steps = (pose, holds) => holds.map((n, frame) => ({seconds: n / ROD_FPS, ...rodHand, pose, frame}));
  const opening = (list, item) => [Object.assign({}, list[0], {show: [item], hide: ["rod"]}), ...list.slice(1)];
  t.script("cast", opening(steps("cast", CAST_HOLDS), "castAgain"));
  t.script("bite", opening([{seconds: BITE_HOLDS[0] / ROD_FPS, ...rodHand, pose: "fish"}, ...steps("bite", BITE_HOLDS.slice(1))], "biting"));
  t.script("reel", opening([{seconds: REEL_FRAMES / ROD_FPS, ...rodHand, pose: "fish"}], "reeling"));

  const rodMix = {sprites: ["rodStill", "rodTug", "rodJig"], stops: [{wind: 0, weights: [4, 3, 1], none: 0}], slotSeconds: 6, salt: 23};
  return {
    line: {id: "line", plate: "line", anchor: LB.anchor},
    rodLaid: {id: "rodLaid", plate: "rodLaid", anchor: LD.anchor, when: ["not-at:fish"]},
    fish: bands,
    rod: {id: "rod", variants: rodMix, anchor: RB.anchor, when: ["at:fish"]},
    landing: {id: "landing", sprite: "landing", anchor: LBX.anchor, hidden: true},
    swings,
    cast: {id: "cast", sprite: "cast", anchor: CB.anchor, hidden: true},
    castAgain: {id: "castAgain", sprite: "castAgain", anchor: CA.anchor, hidden: true},
    biting: {id: "biting", sprite: "biting", anchor: BI.anchor, hidden: true},
    reeling: {id: "reeling", sprite: "reeling", anchor: RL.anchor, hidden: true},
  };
}

// The grill (catch.ts:155-290): on the rocks under the line, 1.15 s out from the tower, a ring of five stones round
// a pit, two behind it and three before; lit, a heap of embers glowing in the pit under the engine's fire, a grate
// over it with two of his fish charring from the tail and the edges in; after, the embers' glow under two of their
// skeletons. He stands between it and the door facing it, his tongs raised. The stones, the pit and the embers'
// glow stand still, plates under the fire; the grate, the fish and the tongs over it.
function keeperGrill(t, griller) {
  const {s} = FYR;
  const c = CELL;
  const G = [1.15 * s, 0.04 * s];
  const top = G[1] + 0.12 * s;
  const off = Math.max(1, Math.floor(0.4 * c));
  const GB = catchBox(Math.floor(G[0] - 0.42 * s), Math.ceil(G[1] + 0.3 * s));
  const GW = Math.ceil(0.84 * s) + 2, GH = Math.ceil(0.3 * s + 0.2 * s) + 2;
  // One stone, i of 5 round the pit, the nearer larger, its top pale and its underside toward the key, its key a
  // pixel off register (catch.ts:182-192).
  const stone = (p, i) => {
    const a = Math.PI * (1.5 + (2 * (i + 0.5)) / 5);
    const at = GB.at(G[0] + 0.27 * Math.cos(a) * s, G[1] - 0.07 * Math.sin(a) * s);
    const r = (0.085 + 0.015 * Math.sin(a)) * s;
    p.ellipse(at[0] + off, at[1] + off, r, 0.75 * r, 3);
    p.ellipse(at[0], at[1], r, 0.75 * r, 1);
    const under = [];
    for (let k = 0; k <= 8; k++) {
      const q = (Math.PI * k) / 8;
      under.push([at[0] + r * Math.cos(q), at[1] + 0.75 * r * Math.sin(q)]);
    }
    p.poly(under, 2);
  };
  const back = t.plate("grillBack", "grill", GW, GH);
  stone(back, 0);
  stone(back, 4);
  const pit = GB.at(...G);
  back.ellipse(pit[0], pit[1], 0.21 * s, 0.05 * s, 4);
  // The heap of embers in the pit, screened orange, sparks on it, under the fire and after it (catch.ts:223-228).
  const heap = t.plate("grillHeap", "grill", GW, GH);
  const h = GB.at(G[0], G[1] + 0.03 * s);
  heap.ellipse(h[0], h[1], 0.19 * s, 0.075 * s, 5, cozy.screen(3, 45, 0.55));
  for (const [dx, dy, ink] of [[-3, 0, 6], [2, -1, 7], [4, 0, 6], [-1, -1, 7]]) heap.box(h[0] + dx - 0.5, h[1] + dy - 0.5, 1, 1, ink);
  // Their glow over the pit once the fire is out, screened orange (catch.ts:230).
  const glow = t.plate("grillGlow", "grill", GW, GH);
  glow.ellipse(pit[0], pit[1], 0.3 * s, 0.12 * s, 5, cozy.screen(3, 45, 0.25));
  glow.ellipse(pit[0], pit[1], 0.18 * s, 0.07 * s, 5, cozy.screen(3, 45, 0.5));

  // Over the fire: the three stones before the pit, and the grate, one clear bar of iron (catch.ts:232-234).
  t.flipbook("grillFront", "grill", GW, GH, 1, (i, f) => {
    for (const k of [1, 2, 3]) stone(f, k);
    const y = GB.at(0, top)[1];
    f.line(...GB.at(G[0] - 0.28 * s, top), GB.at(G[0] + 0.28 * s, top)[0], y, 1, 8);
  }, {fps: 1});
  // Two fish lying on it a pixel clear of the bar, heads out (catch.ts:236-270): raw before it is lit; charring as
  // it burns, the tail and the edges first as the fire flickers, 0.25 + 0.1 sin 2t of heat, in six frames of its
  // 3.1 s; their bones once it is out.
  const len = 0.28 * s;
  const lying = (f, inks) => {
    for (const dir of [1, -1]) {
      const mouth = GB.at(G[0] - 0.29 * dir * s, top + 1 + 0.055 * s);
      drawFish(f, mouth, -dir * Math.PI / 2, len, inks);
    }
  };
  t.flipbook("grillRaw", "grill", GW, GH, 1, (i, f) => lying(f, {key: 15, body: 11, glint: 17, eye: 16}), {fps: 1});
  // Charring (catch.ts:257-262): solar-clawd darkens each pixel by heat × (0.5 + 1.2 × the more of how near the
  // outline it is, within 0.03 s, and how far down toward the tail, from 0.45 of its length); here the whole fish in the
  // edge's tone, then its flesh a point in from the outline down to 0.62 of its length in the flesh's tone, the tail
  // left charred as the edge is, its glint and its eye over them.
  t.flipbook("grillFish", "grill", GW, GH, 6, (i, f) => {
    const heat = 0.25 + 0.1 * Math.sin(2 * (i * 0.5));
    const edge = heat * 1.7, middle = heat * 0.5;
    const tone = (burnt) => (burnt < 0.2 ? 11 : burnt < 0.37 ? 12 : burnt < 0.52 ? 13 : 14);
    lying(f, {key: 15, body: tone(edge)});
    const inset = 1 / len;
    const flesh = limbOutline([0, 0.19], [0, 0.62], 0.17 - inset, Math.max(0.01, 0.08 - inset), 10);
    for (const dir of [1, -1]) {
      const mouth = GB.at(G[0] - 0.29 * dir * s, top + 1 + 0.055 * s);
      // Its length runs out from the mouth toward the grill's middle, as drawFish turns it by −dir × π / 2.
      const at = (u, v) => [mouth[0] + dir * v * len, mouth[1] - dir * u * len];
      f.poly(flesh.map(([u, v]) => at(u, v)), tone(middle));
      drawFish(f, mouth, -dir * Math.PI / 2, len, {glint: 17, eye: 16});
    }
  }, {fps: 2});
  t.flipbook("grillBones", "grill", GW, GH, 1, (i, f) => {
    // What is left of them: a head, a spine with two ribs across, and a tail, in the paper's cream (catch.ts:271-286).
    const w = 2 * Math.max(0.5, 0.1 * c);
    for (const dir of [1, -1]) {
      const mouth = [G[0] - dir * 0.27 * s, top + 0.05 * s];
      const along = (k) => [mouth[0] + dir * 0.24 * s * k, mouth[1]];
      const head = GB.at(...along(0.12));
      f.ellipse(head[0], head[1], 0.04 * s + 0.5, 0.04 * s + 0.5, 9);
      f.line(...GB.at(...along(0.22)), ...GB.at(...along(0.8)), w, 9);
      for (const k of [0.42, 0.62]) {
        const [x, y] = along(k);
        f.line(...GB.at(x, y - 0.05 * s), ...GB.at(x, y + 0.05 * s), w, 9);
      }
      const [tx, ty] = along(1);
      f.line(...GB.at(...along(0.8)), ...GB.at(tx, ty - 0.06 * s), w, 9);
      f.line(...GB.at(...along(0.8)), ...GB.at(tx, ty + 0.06 * s), w, 9);
    }
  }, {fps: 1});
  // His tongs, from his raised front hand as he grills, where his sheet holds it, down to the fish on the grate,
  // their arms parted toward the end, iron as dark as the pit, under him so his hand holds them (catch.ts:162-178).
  // He faces the grill, right.
  const handT = manAt(griller, "grill", 0, "front", true);
  const endT = [G[0] - 0.02 * s, G[1] + 0.2 * s];
  const TB = catchBox(Math.floor(handT[0]) - 3, Math.ceil(handT[1]) + 3);
  const tongsW = Math.ceil(endT[0]) + 4 - (Math.floor(handT[0]) - 3), tongsH = Math.ceil(handT[1]) + 3 - (Math.floor(endT[1]) - 3);
  t.flipbook("tongs", "grill", tongsW, tongsH, 1, (i, f) => {
    const dx = endT[0] - handT[0], dy = endT[1] - handT[1];
    const n = Math.hypot(dx, dy);
    const across = [(-dy / n) * Math.max(1, 0.2 * c), (dx / n) * Math.max(1, 0.2 * c)];
    const hinge = [handT[0] + dx * 0.45, handT[1] + dy * 0.45];
    const w = Math.max(1.5, 0.3 * c);
    f.line(...TB.at(...handT), ...TB.at(...hinge), w, 10);
    f.line(...TB.at(...hinge), ...TB.at(endT[0] + across[0], endT[1] + across[1]), w, 10);
    f.line(...TB.at(...hinge), ...TB.at(endT[0] - across[0], endT[1] - across[1]), w, 10);
  }, {fps: 1});

  // The grill: at it, wherever he was, facing it; its stones set out as he gets there and the fish raw on its grate
  // while he lights it, 2 s; then lit, its fire and smoke burning while the conversation compacts (the fire layer
  // asks for him at "grilling", the same spot as "griller", which he steps to once it is lit), at least 8 s as the
  // director holds this last step while the compaction lasts and its 3 s of embers after.
  t.script("grill", [
    {seconds: LIGHT_S, place: "griller", pose: "light", facingRight: true, show: ["grillBack", "grillFront", "grillRaw"]},
    {
      seconds: GRILL_BURN_MIN_S, place: "grilling", pose: "grill", facingRight: true,
      show: ["grillHeap", "grillGlow", "grillFish", "grillBones", "tongs"], hide: ["grillRaw"],
    },
  ]);

  const at = GB.anchor;
  return {
    back: {id: "grillBack", plate: "grillBack", anchor: at, hidden: true},
    heap: {id: "grillHeap", plate: "grillHeap", anchor: at, hidden: true},
    glow: {id: "grillGlow", plate: "grillGlow", anchor: at, hidden: true, when: ["not-compacting"]},
    front: {id: "grillFront", sprite: "grillFront", anchor: at, hidden: true},
    raw: {id: "grillRaw", sprite: "grillRaw", anchor: at, hidden: true},
    fish: {id: "grillFish", sprite: "grillFish", anchor: at, hidden: true, when: ["compacting"]},
    bones: {id: "grillBones", sprite: "grillBones", anchor: at, hidden: true, when: ["not-compacting"]},
    tongs: {id: "tongs", sprite: "tongs", anchor: TB.anchor, hidden: true, when: ["compacting"]},
  };
}

// The catch and the grill put together: their palettes, places, plates, flipbooks and scripts, and their items.
function keeperCatch(t, parts) {
  const {s} = FYR;
  catchPalettes(t);
  // The grill's fire stands on its place; its smoke rises from 0.7 s over it (catch.ts:299); he grills at
  // "grilling", the same spot as "griller" and one step on from it.
  t.place("grilling", placeAt(0.5 * s, 0));
  t.path("griller", "grilling", "walk");
  t.place("smoke", pointAt(1.15 * s, 0.04 * s + 0.7 * s));
  // His feet at his rod and at the grill, as the walker puts him.
  const line = keeperCatchLine(t, parts, feetAt(placeAt(-1.6 * s, 0)));
  const grill = keeperGrill(t, feetAt(placeAt(0.5 * s, 0)));
  return {line, grill};
}

// The grill's fire and its smoke in one engine layer, between the plates under the fire and the grate over it:
// both while he grills at it and the conversation compacts, the fire Lighthouse's unit, the smoke thick as it burns
// (catch.ts:231, 304). solar-clawd's smoke thins over the embers; here it stops with the fire.
function grillFireLayer(t) {
  const burning = ["at:grilling", "compacting"];
  t.layer({name: "fire", kind: "fire", cadence: 1, params: {
    at: "grill", when: burning, size: FYR.s,
    smoke: {at: "smoke", when: burning, size: FYR.s, strength: 0.9},
  }});
}
