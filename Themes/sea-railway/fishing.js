// His fishing at the deck's left end, after Lighthouse's (Themes/lighthouse/catch.js, "His rod"): the rod in both his hands as he
// fishes, its line down to a float in the water left of the deck's end; the cast, the bite and the reel as scripts
// the round's keys start (routine.js), each a flipbook it shows in place of the rod; the rod leaning on the lamp's
// post while he is away from it. Once a round he reels in a fish and holds it up; the gull flies from its pile to
// the deck beside him, he swings it the fish, and it flies back (or, with the value catch.end = "splash", he lets the
// fish go and it drops back into the water with a splash by the float).
//
// Every point here is in the scene's own coordinates: x from the window's right edge, negative leftward, and y up
// from the horizon. He stands at `rod` facing left: his left edge ROD_X, his feet on PL.walk.

const ROD_X = -236;
// The float's water line: level with the deck's lip and so behind the rails (the far rail is 12 rows nearer, at
// RAIL.far), about 18 pt inside the text's edge at 960 (Task 6 measured open water there, rows -52 to -68).
const FLOAT_Y = -60;

// Where one of his points is at `rod`: his front hand, back hand or eyes in a frame of a pose, facing left
// (cozy.manPoint mirrors it), the pixel's middle.
function manAtRod(pose, frame, which) {
  const [px, py] = cozy.manPoint(pose, frame, which, false);
  return [ROD_X + px + 0.5, PL.walk + 22 - py - 0.5];
}

// A pen that draws in the scene's coordinates into a frame whose top left is (left, top), or that only measures
// what it would draw.
function scenePen(f, left, top) {
  const at = (p) => [p[0] - left, top - p[1]];
  return {
    line: (a, b, w, i) => f.line(...at(a), ...at(b), w, i),
    ellipse: (c, rx, ry, i) => f.ellipse(...at(c), rx, ry, i),
    poly: (pts, i) => f.poly(pts.map(at), i),
    box: (x0, y0, x1, y1, i) => f.box(x0 - left, top - y1, x1 - x0, y1 - y0, i),
  };
}
function measuringPen() {
  const b = {x0: Infinity, x1: -Infinity, y0: Infinity, y1: -Infinity};
  const take = (x, y, r) => {
    b.x0 = Math.min(b.x0, x - r); b.x1 = Math.max(b.x1, x + r);
    b.y0 = Math.min(b.y0, y - r); b.y1 = Math.max(b.y1, y + r);
  };
  return {
    b,
    line: (a, c, w) => { take(a[0], a[1], w / 2 + 0.5); take(c[0], c[1], w / 2 + 0.5); },
    ellipse: (c, rx, ry) => take(c[0], c[1], Math.max(rx, ry)),
    poly: (pts) => pts.forEach((p) => take(p[0], p[1], 0)),
    box: (x0, y0, x1, y1) => { take(x0, y0, 0); take(x1, y1, 0); },
  };
}

// Flipbooks that share one box, the union of every drawing of each, two pixels clear: [{name, frames, draw(k,
// pen), opts}]. Returns the box's anchor, for the item that shows them.
function sceneBooks(t, palette, books) {
  const m = measuringPen();
  for (const bk of books) for (let k = 0; k < bk.frames; k++) bk.draw(k, m);
  const left = Math.floor(m.b.x0) - 2, top = Math.ceil(m.b.y1) + 2;
  const W = Math.ceil(m.b.x1) + 2 - left, H = top - (Math.floor(m.b.y0) - 2);
  for (const bk of books) {
    t.flipbook(bk.name, palette, W, H, bk.frames, (k, f) => bk.draw(k, scenePen(f, left, top)), bk.opts || {fps: 1});
  }
  return {x: -left, y: top, fromRight: true};
}

function catchInks(t) {
  return inkSet(t, sky, "catch", [
    ["rod", ink([0.40, 0.29, 0.24], 0.8, 0.02)],
    ["line", ink([0.24, 0.25, 0.33], 0.8, 0.14)],
    ["red", ink([0.92, 0.25, 0.18], 0.8, 0.02)],
    ["white", pale([0.98, 0.97, 0.92], 0.8, 0.02, 1.4)],
    ["ring", (e) => sky.scale(sky.at(e, 0.8), 0.82)],
    ["foam", pale([0.97, 0.98, 0.99], 0.8, 0.04, 1.4)],
    // The fish's inks are the fore's stone's and the gull's dark, so a fish drawn in the gull's flipbook is the
    // same fish.
    ["fish", ink([0.80, 0.80, 0.77], 0.92, 0.03)],
    ["fishBack", ink([0.32, 0.33, 0.45], 0.92, 0.03)],
    ["fishKey", ink([0.14, 0.14, 0.20], 0.88, 0.02)],
  ]);
}

// A small fish, its mouth at `m`, hanging `a` radians off straight down, `L` long: a body widest a third of the way,
// a forked tail, a key a pixel down and right, its back darker and an eye. `clipY`, when given, keeps only what is
// over that row (a fish coming out of the water, or going into it).
function drawFish(pen, m, a, I, clipY, L) {
  L = L || 11;
  const d = [Math.sin(a), -Math.cos(a)], n = [Math.cos(a), Math.sin(a)];
  const p = (u, v) => [m[0] + d[0] * u * L + n[0] * v, m[1] + d[1] * u * L + n[1] * v];
  const W = [[0, 0.4], [0.12, 1.7], [0.3, 2.4], [0.5, 2.1], [0.68, 1.1], [0.78, 0.6]];
  const right = W.map(([u, w]) => p(u, w)), left = W.map(([u, w]) => p(u, -w)).reverse();
  const body = [...right, p(1.0, 2.6), p(0.9, 0), p(1.0, -2.6), ...left];
  const back = [...W.map(([u, w]) => p(u, w)), ...W.map(([u, w]) => p(u, w * 0.25)).reverse()];
  const cut = (pts) => (clipY === undefined ? pts : clipPolygon(pts, 1, clipY, 1));
  const keyed = cut(body.map(([x, y]) => [x + 1, y - 1]));
  if (keyed.length >= 3) pen.poly(keyed, I.fishKey);
  const b = cut(body);
  if (b.length >= 3) pen.poly(b, I.fish);
  const k = cut(back);
  if (k.length >= 3) pen.poly(k, I.fishBack);
  const eye = p(0.14, -0.9);
  if (clipY === undefined || eye[1] > clipY + 1) pen.box(Math.floor(eye[0]), Math.floor(eye[1]), Math.floor(eye[0]) + 1, Math.floor(eye[1]) + 1, I.fishKey);
}

// The catch's end: "gull", thrown to the gull, which flies from its pile to the deck beside him and back (fore.js,
// gullFlight), or "splash", the fish let go into the water by the float. The alarm or another script cutting in on
// the reel puts the gull back on its pile on one tick, as the engine puts back whatever a dropped script showed (the
// spec's known limits; the moment known-asked-mid-throw).
const CATCH_END = cozy.value("catch.end", "gull");

function fishing(ctx) {
  const {t} = ctx;
  const I = catchInks(t);
  const smooth01 = (a, b, x) => sky.smoothstep(a, b, x);
  const clamp = (v) => Math.max(0, Math.min(1, v));
  const mixP = (p, q, k) => [p[0] + (q[0] - p[0]) * k, p[1] + (q[1] - p[1]) * k];
  const bez = (a, b, c, u) => mixP(mixP(a, b, u), mixP(b, c, u), u);
  // The rod's angle through its keys ([second, angle]) on a monotone cubic: it passes each key at the key's second
  // and never overshoots one. Its slope is zero at the first and the last key and wherever the angle turns or rests,
  // so the rod slows into its ends and sets off from them gently; at a key it only passes through (the cast's lift
  // through 100° and 125°) it keeps going, at the harmonic mean of the slopes either side (Fritsch and Butland).
  const keyed = (keys, u) => {
    const n = keys.length;
    if (u <= keys[0][0]) return keys[0][1];
    if (u >= keys[n - 1][0]) return keys[n - 1][1];
    const h = [], s = [];
    for (let k = 0; k + 1 < n; k++) {
      h.push(keys[k + 1][0] - keys[k][0]);
      s.push((keys[k + 1][1] - keys[k][1]) / h[k]);
    }
    const slope = (k) => {
      if (k === 0 || k === n - 1 || s[k - 1] * s[k] <= 0) return 0;
      const w1 = 2 * h[k] + h[k - 1], w2 = h[k] + 2 * h[k - 1];
      return (w1 + w2) / (w1 / s[k - 1] + w2 / s[k]);
    };
    let k = 0;
    while (u > keys[k + 1][0]) k++;
    const x = (u - keys[k][0]) / h[k], x2 = x * x, x3 = x2 * x;
    return (2 * x3 - 3 * x2 + 1) * keys[k][1] + (x3 - 2 * x2 + x) * h[k] * slope(k)
      + (3 * x2 - 2 * x3) * keys[k + 1][1] + (x3 - x2) * h[k] * slope(k + 1);
  };
  const framesOf = (holds) => holds.flatMap((n, frame) => Array(n).fill(frame));

  // The rod lies along the line through his back and front hands in `fish` 0, its butt ROD_BUTT behind the front
  // hand, its tip ROD_LONG out from it. An angle is the rod's over the water's level, 0 out to sea (left, as he
  // faces), 90 straight up and more behind him. Lighthouse's rod is 42; this one is 28, so that at rest its tip stands over
  // the float about 20 pt inside the text's edge, and so that swung up through the plumb in the cast it stays under
  // the lantern's foot (R13).
  const ROD_LONG = 28, ROD_BUTT = 7, ROD_BUTT_NEAR = 3, ROD_W = 1.5;
  const hand = manAtRod("fish", 0, "front"), backHand = manAtRod("fish", 0, "back");
  const REST = (Math.atan2(hand[1] - backHand[1], backHand[0] - hand[0]) * 180) / Math.PI;
  const along = (deg) => [-Math.cos((deg * Math.PI) / 180), Math.sin((deg * Math.PI) / 180)];
  const rodEnds = (at, deg, butt) => {
    const u = along(deg);
    return {butt: [at[0] - butt * u[0], at[1] - butt * u[1]], tip: [at[0] + ROD_LONG * u[0], at[1] + ROD_LONG * u[1]]};
  };
  const tipRest = rodEnds(hand, REST, ROD_BUTT).tip;
  // The float at rest, plumb under the tip, on its pixel's middle.
  const bobRest = [Math.floor(tipRest[0]) + 0.5, FLOAT_Y];
  const BOB_HUNG = 12;
  const hungFrom = (tip) => [tip[0], tip[1] - BOB_HUNG];

  // The float: white, its upper half red, a pixel's quill on top.
  const bobInk = (pen, at, under) => {
    const rx = 1.8, ry = 2.1 * (1 - 0.45 * under);
    const c = [at[0], at[1] - 1.6 * under];
    pen.ellipse(c, rx, ry, I.white);
    const top = [];
    for (let k = 0; k <= 8; k++) {
      const q = Math.PI * (k / 8);
      top.push([c[0] + rx * Math.cos(q), c[1] + ry * Math.sin(q)]);
    }
    pen.poly(top, I.red);
    if (under < 0.5) pen.box(Math.floor(c[0]), Math.round(c[1] + ry), Math.floor(c[0]) + 1, Math.round(c[1] + ry) + 1, I.red);
  };
  // Rings spreading on the water from x: a dash either side, `ring` 0 to 1; drops thrown up at first.
  const ringInk = (pen, x, ring, drops) => {
    const reach = 3 + 7 * ring, y = Math.round(FLOAT_Y) - 1;
    pen.box(Math.round(x - reach - 3), y, Math.round(x - reach), y + 1, I.ring);
    pen.box(Math.round(x + reach), y, Math.round(x + reach + 3), y + 1, I.ring);
    if (drops && ring < 0.4) {
      pen.box(Math.round(x - 3), Math.round(y + 4 + 6 * ring), Math.round(x - 2), Math.round(y + 5 + 6 * ring), I.foam);
      pen.box(Math.round(x + 2), Math.round(y + 5 + 4 * ring), Math.round(x + 3), Math.round(y + 6 + 4 * ring), I.foam);
    }
  };
  // A splash where something falls into the water at x, `age` seconds after: a white spout that sinks back, four
  // drops thrown up and out, falling on parabolas, and two rings of dashes spreading, the inner one foam at first.
  const SPLASH_S = 1.1;
  const splashInk = (pen, x, age) => {
    const y = Math.round(FLOAT_Y) - 1, cx = Math.round(x);
    const spout = age < 0.3 ? Math.round(5 * (1 - age / 0.3)) : 0;
    if (spout > 0) pen.box(cx - 1, y + 1, cx + 1, y + 1 + spout, I.foam);
    if (age < 0.5) {
      for (const [dx, v] of [[-1.5, 42], [-0.8, 52], [0.8, 50], [1.5, 40]]) {
        const h = v * age - 0.5 * 260 * age * age;
        if (h < 0) continue;
        const px = Math.round(cx + dx * (2 + 16 * age)), py = Math.round(y + 1 + h);
        pen.box(px, py, px + 1, py + 1, I.foam);
      }
    }
    for (const [late, ink] of [[0, I.ring], [0.3, I.ring]]) {
      const a = age - late;
      if (a < 0 || a > 0.8) continue;
      const reach = 2 + 12 * a, len = a < 0.4 ? 4 : 3;
      const first = late === 0 && a < 0.35 ? I.foam : ink;
      pen.box(Math.round(cx - reach - len), y, Math.round(cx - reach), y + 1, first);
      pen.box(Math.round(cx + reach), y, Math.round(cx + reach + len), y + 1, first);
    }
  };

  // One drawing of the rod: where the front hand is, the rod's angle and how far its butt reaches behind the hand;
  // where the float is and how far a fish has it under (0 to 1); a ring where it landed (0 to 1, or none); a fish
  // hanging on the line under the float ({mouth, angle, clip}).
  const rodState = (at, deg, butt, extra) => Object.assign({hand: at, deg, butt, bob: bobRest, under: 0, ring: -1}, extra);
  const rodAt = (pen, st) => {
    const {butt, tip} = rodEnds(st.hand, st.deg, st.butt);
    const bob = st.bob;
    if (bob) pen.line(tip, [bob[0], bob[1] - 1.6 * st.under], 1, I.line);
    // The hook's line from the float down to the fish's mouth, over the water only; none once the fish is off it.
    if (st.fish && !st.fish.free) {
      const end = [st.fish.mouth[0], Math.max(st.fish.mouth[1], FLOAT_Y)];
      if (bob[1] - 2 > end[1]) pen.line([bob[0], bob[1] - 2], end, 1, I.line);
    }
    pen.line(butt, tip, ROD_W, I.rod);
    if (st.fish) drawFish(pen, st.fish.mouth, st.fish.angle, I, st.fish.clip);
    if (bob) bobInk(pen, bob, st.under);
    if (st.ring >= 0 && st.ring < 1) ringInk(pen, st.ringAt === undefined ? bobRest[0] : st.ringAt, st.ring, st.drops !== false);
    if (st.splash !== undefined && st.splash >= 0 && st.splash < SPLASH_S) splashInk(pen, st.splashAt, st.splash);
  };
  const statesBook = (name, states, fps, hold) => ({
    name, frames: states.length, draw: (k, pen) => rodAt(pen, states[k]), opts: hold ? {fps, hold: true} : {fps},
  });

  // At rest, and its small moves: a fish tugging the float under, the tip pulled down a little after it; and a jig,
  // the tip up and down twice, the float moving a pixel. The three share one box, as one item's variants do.
  const TUG_FPS = 10, TUG_FRAMES = 13, JIG_FPS = 8, ROD_JIG = 5, JIG = [0, 1, 0, 1, 0, 0];
  const tugStates = [];
  for (let i = 0; i < TUG_FRAMES; i++) {
    const since = i / TUG_FPS;
    const tug = smooth01(0, 0.15, since) * smooth01(1.2, 0.7, since);
    tugStates.push(rodState(hand, REST - 4 * tug, ROD_BUTT, {under: tug}));
  }
  const jigStates = JIG.map((w) => rodState(hand, REST + ROD_JIG * w, ROD_BUTT, {bob: [bobRest[0] + w, bobRest[1]]}));
  const rodAnchor = sceneBooks(t, "catch", [
    statesBook("rodStill", [rodState(hand, REST, ROD_BUTT)], 1),
    statesBook("rodTug", tugStates, TUG_FPS),
    statesBook("rodJig", jigStates, JIG_FPS, true),
  ]);

  // Leaning on the lamp's post while he is away: its butt on the deck by the post's foot, its tip against the
  // post's shaft under the lantern's foot, the float hooked onto the rod a third of the way up, its line wound along
  // the rod (a line drawn beside it would leave pixels partly covered between the two, check M2).
  const leanFoot = [POST - 7.5, PL.back - 1.5], leanTip = [POST - 1.5, PL.back - 1.5 + 28.5];
  const leanFloat = mixP(leanFoot, leanTip, 0.3);
  const leanInk = (pen) => {
    pen.line(leanFoot, leanTip, ROD_W, I.rod);
    bobInk(pen, [leanFloat[0] - 2, leanFloat[1]], 0);
  };
  const leanAnchor = sceneBooks(t, "catch", [{name: "rodLean", frames: 1, draw: (k, pen) => leanInk(pen)}]);

  // Fishing's moves, each a script a key of his day starts and a flipbook the script shows, at the scene's own rate
  // of 24 drawings a second and held on the last: the rod sweeps instead of stepping, and since a hold of his own
  // pose is a whole number of drawings, the frame he shows changes only on a drawing and the rod stays in his hands.
  const ROD_FPS = 24;
  // The cast, through `cast` 0–3 held 0.5, 0.375, 0.375 and 0.5 s: the rod lifted from rest through the plumb while
  // his hands are low (`cast` 0), so that its tip passes under the lantern's foot; swung back over his shoulder past
  // the post while his hands are high (`cast` 1); thrown forward to 18° as he steps (`cast` 2), and back to rest as
  // he follows through. The float, hung under the tip, trails behind it, flies from where it is at 1.0 s in an arc
  // and lands at its place at 1.625 s with a ring.
  const CAST_HOLDS = [12, 9, 9, 12];
  const CAST_KEYS = [[0, REST], [0.375, 100], [0.5, 125], [0.75, 135], [1.125, 18], [1.625, REST]];
  const castFrames = framesOf(CAST_HOLDS);
  // Where the rod is at second q of the cast: his front hand in the pose's frame drawn then, the angle on its curve.
  const castAtQ = (q) => {
    const i = Math.max(0, Math.min(castFrames.length - 1, Math.floor(q * ROD_FPS + 1e-9)));
    const at = manAtRod("cast", castFrames[i], "front");
    const deg = keyed(CAST_KEYS, q);
    return {q, at, deg, tip: rodEnds(at, deg, ROD_BUTT_NEAR).tip};
  };
  // The float on its line until it flies: it hangs BOB_HUNG under the tip at rest, and as the rod sweeps it lags,
  // the line leaning back against the tip's way, the more the faster the tip goes (BOB_LAG seconds of the tip's
  // speed against the line's own fall). The speed is the angle's alone, with his hand held where it is, so that his
  // pose's next frame does not jerk the float, and it is eased over the drawings before, so that when the rod is
  // thrown forward the float swings round over the tip instead of jumping to the other side. Through the throw it is
  // drawn in to just under the tip, where it is let go at 1.0 s as before.
  const BOB_LAG = 1 / 140, BOB_EASE = 0.45;
  const trail = [];
  {
    let ease = [0, 0];
    for (let i = 0; i <= ROD_FPS; i++) {
      const {at, deg, tip} = castAtQ(i / ROD_FPS);
      const dq = 0.5 / ROD_FPS;
      const ahead = rodEnds(at, keyed(CAST_KEYS, i / ROD_FPS + dq), ROD_BUTT_NEAR).tip;
      const back = rodEnds(at, keyed(CAST_KEYS, Math.max(0, i / ROD_FPS - dq)), ROD_BUTT_NEAR).tip;
      const speed = [(ahead[0] - back[0]) / (2 * dq), (ahead[1] - back[1]) / (2 * dq)];
      ease = i === 0 ? speed : mixP(ease, speed, BOB_EASE);
      const lean = [-ease[0] * BOB_LAG, -1 - ease[1] * BOB_LAG];
      const n = Math.hypot(lean[0], lean[1]);
      const lagged = [tip[0] + (BOB_HUNG * lean[0]) / n, tip[1] + (BOB_HUNG * lean[1]) / n];
      trail.push(mixP(lagged, [tip[0], tip[1] - 4], smooth01(0.75, 1.0, i / ROD_FPS)));
    }
  }
  const flight = trail[ROD_FPS];
  const castStates = castFrames.map((frame, i) => {
    const {q, at, deg} = castAtQ(i / ROD_FPS);
    let bob, ring = -1;
    if (i < ROD_FPS) {
      bob = trail[i];
    } else if (q < 1.625) {
      bob = bez(flight, [(flight[0] + bobRest[0]) / 2, Math.max(flight[1], bobRest[1]) + 12], bobRest, (q - 1.0) / 0.625);
    } else {
      bob = bobRest;
      ring = 0.1;
    }
    return rodState(at, deg, ROD_BUTT_NEAR, {bob, ring});
  });
  const castAnchor = sceneBooks(t, "catch", [statesBook("casting", castStates, ROD_FPS, true)]);

  // A bite: the float dips twice and goes under by 0.625 s while he stands as he fishes; then through `bite` 0–3,
  // held 0.375, 0.25, 1.0 and 0.625 s, the tip pulled down after it, struck up 18° too late, the float jumping out of
  // the water and falling back with a ring, and the rod sinking back to rest.
  const BITE_HOLDS = [15, 9, 6, 24, 15];
  const biteStates = framesOf(BITE_HOLDS).map((step, i) => {
    const q = i / ROD_FPS;
    const at = step === 0 ? hand : manAtRod("bite", step - 1, "front");
    const butt = step === 0 ? ROD_BUTT : ROD_BUTT_NEAR;
    const deg = keyed([[0, REST], [0.625, REST], [0.75, REST - 5], [1.0, REST - 5], [1.125, REST + 18], [1.25, REST + 16],
      [2.25, REST + 4], [2.875, REST]], q);
    let under = 0, bob = bobRest, ring = -1;
    if (q < 0.125 || (q >= 0.25 && q < 0.375)) under = 0.5;
    else if (q >= 0.5 && q < 1.125) under = 1;
    else if (q >= 1.125 && q < 1.5) {
      const v = (q - 1.125) / 0.375;
      bob = [bobRest[0] + 2 * v, bobRest[1] + 8 * Math.sin(Math.PI * v)];
    } else if (q >= 1.5 && q < 2.1) ring = (q - 1.5) / 0.6;
    return rodState(at, deg, butt, {bob, under, ring});
  });
  const biteAnchor = sceneBooks(t, "catch", [statesBook("biting", biteStates, ROD_FPS, true)]);

  // Reeling in before he goes: the float drawn in toward the deck's end and lifted to hang under the tip, as the
  // rod leaning on the post has it.
  const REEL_FRAMES = 30;
  const nearDeck = [bobRest[0] + 12, bobRest[1] + 1];
  const reelStates = [];
  for (let i = 0; i < REEL_FRAMES; i++) {
    const q = i / ROD_FPS;
    const bob = q < 0.75 ? mixP(bobRest, nearDeck, q / 0.75) : mixP(nearDeck, hungFrom(tipRest), clamp((q - 0.75) / 0.375));
    reelStates.push(rodState(hand, REST, ROD_BUTT, {bob}));
  }
  const reelAnchor = sceneBooks(t, "catch", [statesBook("reeling", reelStates, ROD_FPS, true)]);

  // The rod set by against the lamp's post and taken from it again, each ten drawings at 24 a second, held on the
  // last. A rod is its butt, its angle and its length, in his hands as the cast's first drawing holds it (`cast` 0,
  // his hands low) or leaning as rodLean has it; between the two the three go along together, eased at both ends, so
  // the tip swings up in an arc and the butt comes down onto the deck by the post's foot. The float hangs under the
  // tip as he lifts and is hooked onto the rod a third of the way up as it comes to lean, where rodLean has it. The
  // drawing that is the lean, or the cast's first, is drawn with their own strokes, so the hand-over to rodLean when
  // he walks off and to the cast when he takes it is the same pixels.
  const HANDOVER = 10;
  const liftHand = manAtRod("cast", 0, "front");
  const leanDeg = (Math.atan2(leanTip[1] - leanFoot[1], leanFoot[0] - leanTip[0]) * 180) / Math.PI;
  const leaning = {butt: leanFoot, deg: leanDeg, long: Math.hypot(leanTip[0] - leanFoot[0], leanTip[1] - leanFoot[1])};
  const held = (at, deg, butt) => ({butt: rodEnds(at, deg, butt).butt, deg, long: butt + ROD_LONG});
  const lifted = held(liftHand, REST, ROD_BUTT_NEAR);
  const between = (a, b, e) => ({butt: mixP(a.butt, b.butt, e), deg: a.deg + (b.deg - a.deg) * e, long: a.long + (b.long - a.long) * e});
  const onRod = (r, f) => {
    const u = along(r.deg);
    return [r.butt[0] + f * r.long * u[0], r.butt[1] + f * r.long * u[1]];
  };
  const hookOf = (r) => { const p = onRod(r, 0.3); return [p[0] - 2, p[1]]; };
  const handoverInk = (pen, st) => {
    if (st.lean) return leanInk(pen);
    if (st.cast) return rodAt(pen, castStates[0]);
    const tip = onRod(st.rod, 1);
    pen.line(tip, st.bob, 1, I.line);
    pen.line(st.rod.butt, tip, ROD_W, I.rod);
    bobInk(pen, st.bob, 0);
    if (st.ring >= 0 && st.ring < 1) ringInk(pen, bobRest[0], st.ring, true);
  };
  // On the way up: from rod a to the lean at e, the float let go from under the tip onto its hook as it comes.
  const goingUp = (a, e) => {
    if (e >= 1) return {lean: true};
    const rod = between(a, leaning, e);
    return {rod, bob: mixP(hungFrom(onRod(rod, 1)), hookOf(rod), e * e)};
  };
  // Set by after reeling up: lifted in `cast` 0 from where the cast's first drawing has it, leaning by the seventh
  // drawing, as he lowers his hands to `stand`.
  const setByStates = [];
  for (let k = 0; k < HANDOVER; k++) setByStates.push(goingUp(lifted, smooth01(-1, 6, k)));
  // Flicked by from fishing, in `fish` for three drawings: the tip jerked up 20° and the float snatched out of the
  // water with a ring and drops, flying up in an arc to hang under the tip; then as the set-by, from there.
  const flicked = held(liftHand, REST + 20, ROD_BUTT_NEAR);
  const flickedBy = [];
  const caught = goingUp(flicked, smooth01(2, 6, 3)).bob;
  for (let k = 0; k < HANDOVER; k++) {
    if (k < 3) {
      const rod = held(hand, REST + 20 * smooth01(-1, 3, k), ROD_BUTT);
      const v = (k + 1) / 4;
      const bulge = [Math.min(bobRest[0], caught[0]) - 6, (bobRest[1] + caught[1]) / 2 + 6];
      flickedBy.push({rod, bob: bez(bobRest, bulge, caught, v), ring: (k + 1) / 5});
    } else {
      flickedBy.push(Object.assign(goingUp(flicked, smooth01(2, 6, k)), {ring: (k + 1) / 5}));
    }
  }
  // Taken from the post in `cast` 0: held there a drawing, then brought down to where the cast begins, the float
  // let off its hook to hang under the tip, and on the last drawing the cast's first.
  const takenStates = [{lean: true}];
  for (let k = 1; k < HANDOVER - 1; k++) {
    const e = smooth01(0, HANDOVER - 1, k);
    const rod = between(leaning, lifted, e);
    takenStates.push({rod, bob: mixP(hookOf(rod), hungFrom(onRod(rod, 1)), e)});
  }
  takenStates.push({cast: true});
  const handoverBook = (name, states) => ({name, frames: states.length, draw: (k, pen) => handoverInk(pen, states[k]), opts: {fps: ROD_FPS, hold: true}});
  const handoverAnchor = sceneBooks(t, "catch", [
    handoverBook("rodSetBy", setByStates), handoverBook("rodFlickedBy", flickedBy), handoverBook("rodTaken", takenStates),
  ]);

  // The catch, at the scene's 24 drawings a second where something travels (the reel, the let-go and the throw to
  // the gull), and at twelve for the held fish, which wriggles on the spot. Reeled in (2 s, in `fish`): the float
  // tugged under twice, drawn in a little toward the deck, the fish breaking the water with a splash at 1.25 s and
  // lifted out to hang under the float, its tail last out of the water. Held up (in `land`, his front hand higher,
  // the back on the butt): it wriggles on the line. Let go (in `land`): it slips off the hook, falls into the water
  // by the float with a splash, and the rings spread; the float swings under the tip.
  const FPS = 24, HOLD_FPS = 12;
  const FISH_DROP = 4, FISH_LONG = 11;
  const reelFishStates = [];
  const pulled = [bobRest[0] + 5, bobRest[1]];
  for (let i = 0; i < 2 * FPS; i++) {
    const q = i / FPS;
    let bob, under = 0, fish, ring = -1, ringAt, deg = REST + 6 * smooth01(1.0, 1.9, q);
    const {tip} = rodEnds(hand, deg, ROD_BUTT);
    if (q < 0.5) {
      bob = bobRest;
      under = q < 0.17 || (q >= 0.33 && q < 0.42) ? 0.8 : 0;
    } else if (q < 1.25) {
      bob = mixP(bobRest, pulled, (q - 0.5) / 0.75);
      under = 0.4;
    } else {
      const k = smooth01(1.25, 2.0, q);
      bob = mixP(pulled, [tip[0], tip[1] - 6], k);
      const mouth = [bob[0], bob[1] - FISH_DROP - 2];
      fish = {mouth, angle: 0.35 * Math.sin(q * 14), clip: FLOAT_Y - 1};
      ring = (q - 1.25) / 0.75;
      ringAt = pulled[0];
    }
    reelFishStates.push(rodState(hand, deg, ROD_BUTT, {bob, under, fish, ring, ringAt}));
  }
  const landHand = manAtRod("land", 0, "front"), landBack = manAtRod("land", 0, "back");
  const LAND_DEG = (Math.atan2(landHand[1] - landBack[1], landBack[0] - landHand[0]) * 180) / Math.PI;
  const landTip = rodEnds(landHand, LAND_DEG, ROD_BUTT_NEAR).tip;
  const holdBob = [landTip[0], landTip[1] - 6];
  const holdStates = [];
  for (let i = 0; i < 30; i++) {
    const q = i / HOLD_FPS;
    const wr = Math.sin(q * 9) * (0.6 + 0.4 * Math.sin(q * 2.3));
    const sway = Math.round(wr);
    holdStates.push(rodState(landHand, LAND_DEG - 2 * Math.abs(wr), ROD_BUTT_NEAR, {
      bob: [holdBob[0] + sway, holdBob[1]], fish: {mouth: [holdBob[0] + sway, holdBob[1] - FISH_DROP - 2], angle: 0.5 * wr},
    }));
  }
  // Let go: off the hook at 0.25 s, the fish falls free (from rest, on a parabola of 320 pt/s²), head first, into
  // the water by the float, and the splash plays there.
  const releaseStates = [];
  const dropFrom = [holdBob[0], holdBob[1] - FISH_DROP - 2];
  const into = 0.25 + Math.sqrt((2 * (dropFrom[1] - FLOAT_Y)) / 320);
  const RELEASE_FRAMES = Math.ceil((into + SPLASH_S) * FPS);
  for (let i = 0; i < RELEASE_FRAMES; i++) {
    const q = i / FPS;
    let fish;
    const fall = q < 0.25 ? 0 : 0.5 * 320 * Math.pow(q - 0.25, 2);
    const mouth = [dropFrom[0] - 1.5 * clamp((q - 0.25) * 4), dropFrom[1] - fall];
    if (mouth[1] > FLOAT_Y - FISH_LONG - 4) fish = {mouth, angle: 0.25 + 0.6 * clamp((q - 0.25) * 2), clip: FLOAT_Y - 1, free: q >= 0.25};
    const swing = q < 0.25 ? 0 : 2 * Math.sin((q - 0.25) * 10) * Math.exp(-(q - 0.25) * 2.5);
    releaseStates.push(rodState(landHand, LAND_DEG + 3 * clamp((q - 0.25) * 4), ROD_BUTT_NEAR, {
      bob: [holdBob[0] + swing, holdBob[1] + 2 * clamp((q - 0.25) * 4)], fish, splash: q - into, splashAt: dropFrom[0] - 1.5,
    }));
  }
  // Thrown to the gull (catch.end = "gull"), over 1.25 s: the rod swung up from where he held the fish, through the
  // plumb while his hands are low (`cast` 0) and back over his shoulder (`cast` 1), the fish swinging on its line
  // behind the tip; at 0.75 s it comes off and flies in an arc down onto the deck, where it lies by the gull's beak.
  const FLING_FRAMES = 30;
  const GULL_DECK = [-196, -59];
  const fishOnDeck = {mouth: [-212.5, -57.5], angle: Math.PI / 2};
  const flingStates = [];
  let offAt = null;
  for (let i = 0; i < FLING_FRAMES; i++) {
    const q = i / FPS;
    const at = manAtRod("cast", q < 0.5 ? 0 : 1, "front");
    const deg = keyed([[0, LAND_DEG + 10], [0.45, 100], [0.5, 122], [0.75, 132], [1.25, 132]], q);
    const {tip} = rodEnds(at, deg, ROD_BUTT_NEAR);
    let fish, bob;
    if (q < 0.75) {
      bob = [tip[0] - 2 * clamp(q * 3), tip[1] - 6];
      fish = {mouth: [bob[0] - 3 * clamp((q - 0.4) * 4), bob[1] - FISH_DROP - 2], angle: -0.9 * clamp((q - 0.3) * 3)};
    } else {
      if (!offAt) offAt = [tip[0] - 5, tip[1] - 6 - FISH_DROP - 2];
      const u = clamp((q - 0.75) / 0.4);
      const top = [(offAt[0] + fishOnDeck.mouth[0]) / 2, offAt[1] + 6];
      fish = {mouth: bez(offAt, top, fishOnDeck.mouth, u), angle: -0.9 + (fishOnDeck.angle + 0.9) * u, free: true};
      if (u >= 1) fish = Object.assign({}, fishOnDeck, {free: true});
      bob = hungFrom(tip);
    }
    flingStates.push(rodState(at, deg, ROD_BUTT_NEAR, {bob, fish}));
  }
  const reelFishAnchor = sceneBooks(t, "catch", [statesBook("reelFish", reelFishStates, FPS, true)]);
  const holdAnchor = sceneBooks(t, "catch", [statesBook("holdFish", holdStates, HOLD_FPS)]);
  const releaseAnchor = sceneBooks(t, "catch", [statesBook("release", releaseStates, FPS, true)]);

  // The scripts, at his rod facing the sea. Each first step puts its flipbook in his hands in place of the rod; the
  // script's end gives the rod back. A step in `fish` holds the frame the key in charge holds, the stance of the
  // half.
  const rodHand = {place: "rod", facingRight: false};
  const steps = (pose, holds, fps) => holds.map((n, frame) => ({seconds: n / (fps || ROD_FPS), ...rodHand, pose, frame}));
  const opening = (list, item, more) => [Object.assign({}, list[0], {show: [item], hide: ["rod"].concat(more || [])}), ...list.slice(1)];
  const castSteps = steps("cast", CAST_HOLDS);
  t.script("cast", opening(castSteps, "casting"));
  t.script("bite", opening([{seconds: BITE_HOLDS[0] / ROD_FPS, ...rodHand, pose: "fish"}, ...steps("bite", BITE_HOLDS.slice(1))], "biting"));
  // Reeled up and set by against the post before he goes: lifted in `cast` 0 and let go as he lowers his hands.
  t.script("reelUp", opening([
    {seconds: REEL_FRAMES / ROD_FPS, ...rodHand, pose: "fish"},
    {seconds: 7 / ROD_FPS, ...rodHand, pose: "cast", frame: 0, show: ["rodSetBy"], hide: ["reeling"]},
    {seconds: 3 / ROD_FPS, ...rodHand, pose: "stand"},
  ], "reeling"));
  // His fireflies sent to a tab while he fishes: the float flicked in and the rod stood against the post (within the
  // half second before the gesture), his cap lifted with his hands free, the rod taken again and cast. The rod is in
  // one place on every drawing: rodFlickedBy holds the lean through the gesture until rodTaken takes over from it.
  t.script("sendLight", [
    {seconds: 3 / ROD_FPS, ...rodHand, pose: "fish", show: ["rodFlickedBy"], hide: ["rod"]},
    {seconds: 4 / ROD_FPS, ...rodHand, pose: "cast", frame: 0},
    {seconds: 3 / ROD_FPS, ...rodHand, pose: "stand"},
    {seconds: 2.0, ...rodHand, pose: "stand", send: true},
    {seconds: HANDOVER / ROD_FPS, ...rodHand, pose: "cast", frame: 0, show: ["rodTaken"], hide: ["rodFlickedBy"]},
    Object.assign({}, castSteps[0], {show: ["casting"], hide: ["rodTaken"]}),
    ...castSteps.slice(1),
  ]);
  t.send("sendLight");
  // The catch's end, all of it inside this one script, since what a step shows is put back when its script ends:
  // reeled in, held up, thrown to the gull (or let go, the splash), and cast again, so that the script ends as the
  // rod's own drawing has it.
  const gullItems = [];
  if (CATCH_END === "gull") {
    // The gull's flipbook and track run from the reel's first step: it takes off at 0.5 s, is on the deck by 6.0 s,
    // has the fish at 7.25 s, takes off at 9.0 s and stands on its pile again, facing left, by 15.0 s; the script
    // ends at 15.375 s, when the gull on the pile is given back; its last step begins at 14.875 s.
    gullItems.push(...gullFlight(ctx, GULL_DECK, fishOnDeck));
    gullItems.push({id: "fling", sprite: "fling", anchor: sceneBooks(t, "catch", [statesBook("fling", flingStates, FPS, true)]), hidden: true});
    gullItems.push({id: "reeled", sprite: "reeled", anchor: sceneBooks(t, "catch", [statesBook("reeled", [reelStates[REEL_FRAMES - 1]], 1)]), hidden: true});
    gullItems.push({id: "rodHeld", sprite: "rodStill", anchor: rodAnchor, hidden: true});
    t.script("reel", [
      {seconds: reelFishStates.length / FPS, ...rodHand, pose: "fish", show: ["reelFish", "gullFishUnder", "gullFly", "gullFish"], hide: ["rod", "gull"]},
      {seconds: 4.0, ...rodHand, pose: "land", frame: 0, show: ["holdFish"], hide: ["reelFish"]},
      {seconds: 0.5, ...rodHand, pose: "cast", frame: 0, show: ["fling"], hide: ["holdFish"]},
      {seconds: 0.75, ...rodHand, pose: "cast", frame: 1},
      {seconds: 1.5, ...rodHand, pose: "fish", show: ["reeled"], hide: ["fling"]},
      Object.assign({}, castSteps[0], {show: ["casting"], hide: ["reeled"]}),
      ...castSteps.slice(1),
      {seconds: 4.375, ...rodHand, pose: "fish", show: ["rodHeld"], hide: ["casting"]},
      // The gull is back on its pile at 14.5 s, before this last step begins, and faces left by 15.0, before the script
      // ends and the pile's own gull is given back.
      {seconds: 0.5, ...rodHand, pose: "fish", hide: ["gullFishUnder", "gullFish"]},
    ]);
  } else {
    t.script("reel", [
      {seconds: reelFishStates.length / FPS, ...rodHand, pose: "fish", show: ["reelFish"], hide: ["rod"]},
      {seconds: 2.5, ...rodHand, pose: "land", frame: 0, show: ["holdFish"], hide: ["reelFish"]},
      {seconds: releaseStates.length / FPS, ...rodHand, pose: "land", frame: 0, show: ["release"], hide: ["holdFish"]},
      Object.assign({}, castSteps[0], {show: ["casting"], hide: ["release"]}),
      ...castSteps.slice(1),
    ]);
  }

  const rodMix = {sprites: ["rodStill", "rodTug", "rodJig"], stops: [{wind: 0, weights: [4, 3, 1], none: 0}], slotSeconds: 6, salt: 23};
  return [
    {id: "rodLean", sprite: "rodLean", anchor: leanAnchor, when: ["not-at:rod"]},
    {id: "rod", variants: rodMix, anchor: rodAnchor, when: ["at:rod"]},
    {id: "casting", sprite: "casting", anchor: castAnchor, hidden: true},
    {id: "biting", sprite: "biting", anchor: biteAnchor, hidden: true},
    {id: "reeling", sprite: "reeling", anchor: reelAnchor, hidden: true},
    {id: "reelFish", sprite: "reelFish", anchor: reelFishAnchor, hidden: true},
    {id: "holdFish", sprite: "holdFish", anchor: holdAnchor, hidden: true},
    {id: "release", sprite: "release", anchor: releaseAnchor, hidden: true},
    {id: "rodSetBy", sprite: "rodSetBy", anchor: handoverAnchor, hidden: true},
    {id: "rodFlickedBy", sprite: "rodFlickedBy", anchor: handoverAnchor, hidden: true},
    {id: "rodTaken", sprite: "rodTaken", anchor: handoverAnchor, hidden: true},
    ...gullItems,
  ];
}
