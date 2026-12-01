// What moves on the mountain.
//
// - The raven on the crag's lowest ledge over the roof. It stands on the ledge's snow facing the valley, and in a loop
//   of twelve seconds it flicks its tail, looks back over its shoulder and calls three times. Four drawings on whole
//   pixels, a pixel between two of them at most.
// - Its mate, now and then by day: it glides out from behind the crag's edge above the ledge, flies down and sits a
//   while on the snowman's head (on its cap, once it has one), or on the cairn at the brow while there is no head;
//   it calls to the ledge, turns, and flies back up behind the crag. A scheduled item only adds pixels, so the raven
//   on the ledge stays where it is: the visitor is a second bird. One book plays the whole visit, and three items
//   show it, each on its own track to its own perch and each while the snowman has what it sits on, so only one of
//   them is ever drawn.
// - A fox, far off at dawn and at dusk: it comes out from behind the nearest far range's shoulder, trots across the
//   snow on the range behind it, stops to sniff and look, trots on and goes behind the next shoulder. It is in the
//   mist's own tone, as Deepwood's deer is. The ranges stand in `back`, under the fox, so its book cuts it where a
//   shoulder stands in front of it.

// Where the raven on the ledge stands: x from the window's right edge, y up from the horizon.
const RAVEN = {x: -55, y: 98};

// The raven on its ledge in its four poses, facing left, its feet at (0, 0): "sit", "flick", "back" or "call".
function sittingRaven(c, T, pose) {
  // Its legs, its belly and its body, heavier toward the breast.
  c.box(-1, 0, 0, 2, T.raven);
  c.box(1, 0, 2, 2, T.raven);
  c.box(-2, 2, 4, 3, T.raven);
  c.box(-3, 3, 6, 4, T.raven);
  c.box(-4, 4, 4, 5, T.raven);
  c.box(-4, 5, 2, 6, T.raven);
  c.box(-2, 5, 1, 6, T.ravenLit);
  // Its tail, out over the ledge or flicked up.
  if (pose === "flick") { c.box(4, 3, 8, 4, T.raven); c.box(6, 4, 9, 5, T.raven); }
  else { c.box(4, 2, 8, 3, T.raven); c.box(6, 1, 9, 2, T.raven); }
  // Its neck and head, raised when it calls, and the heavy beak: toward the valley, over its shoulder, or open.
  const up = pose === "call" ? 1 : 0;
  c.box(-5, 6, -1, 7 + up, T.raven);
  c.box(-6, 7 + up, -2, 9 + up, T.raven);
  c.box(-5, 9 + up, -3, 10 + up, T.raven);
  if (pose === "back") c.box(-2, 7, 0, 8, T.ravenLit);
  else if (pose === "call") { c.box(-8, 9, -6, 10, T.ravenLit); c.box(-8, 7, -6, 8, T.ravenLit); }
  else c.box(-8, 7, -6, 8, T.ravenLit);
}

// The raven in the air, seen from the side and facing left, in the same frame as it sits: its feet's point at (0, 0),
// its body's middle five rows over it. `wings` is "up", "level", "down" or "land" (wings raised back, legs reaching
// down for the perch).
function flyingRaven(c, T, wings) {
  // The body, the head with its heavy beak, and the wedge of the tail.
  c.box(-4, 4, 5, 7, T.raven);
  c.box(-3, 3, 3, 4, T.raven);
  c.box(-7, 5, -4, 8, T.raven);
  c.box(-9, 6, -7, 7, T.ravenLit);
  if (wings === "land") {
    // Tail fanned down to brake, legs out under it.
    c.box(5, 3, 8, 5, T.raven);
    c.box(8, 1, 10, 4, T.raven);
    c.box(-2, 0, -1, 3, T.raven);
    c.box(0, 0, 1, 3, T.raven);
  } else {
    c.box(5, 4, 8, 6, T.raven);
    c.box(8, 3, 10, 6, T.raven);
  }
  // The near wing; the far one is behind the body.
  if (wings === "up" || wings === "land") {
    c.box(-1, 7, 3, 9, T.raven);
    c.box(0, 9, 4, 11, T.raven);
    c.box(2, 11, 5, 13, T.raven);
    c.box(3, 13, 6, 14, T.raven);
    c.box(4, 14, 5, 15, T.raven);
    c.box(6, 14, 7, 15, T.raven);
    c.box(-1, 8, 1, 9, T.ravenLit);
  } else if (wings === "level") {
    c.box(-2, 6, 3, 8, T.raven);
    c.box(0, 8, 6, 9, T.raven);
    c.box(3, 9, 9, 10, T.raven);
    c.box(6, 10, 10, 11, T.raven);
    c.box(-2, 7, 2, 8, T.ravenLit);
  } else {
    c.box(-1, 2, 4, 4, T.raven);
    c.box(1, 0, 5, 2, T.raven);
    c.box(2, -1, 5, 0, T.raven);
    c.box(3, -2, 4, -1, T.raven);
    c.box(-1, 3, 1, 4, T.ravenLit);
  }
}

// The visit, at RAVEN_FPS: the second each part of it begins. It glides out from behind the crag's edge, flies down to
// its perch, sits, flies back up and glides in behind the edge again. Its event lasts 30 s.
const RAVEN_FPS = 10;
const VISIT = {out: 0, fly: 11, land: 97, sit: 101, turn: 189, rise: 199, back: 201, home: 289, gone: 300};
// The crag's edge it comes out from behind (fells.js, the tor's outline from (-58, 135) down to (-56, 117)), and the
// point where its feet's point is while it glides out and back in: its body clear of the edge and of the ledge's snow.
const CRAG = {x0: -58, y0: 135, x1: -56, y1: 117};
const RIM = {x: -68, y: 121};
// How far right of RIM it starts, behind the edge, and how far it glides a drawing while it comes out or goes in.
const RAVEN_HIDE = 20, RAVEN_GLIDE = 2;
// Its perches, its feet's point: on the snowman's head, on its cap, on the cairn's top stone (snowman.js, fells.js).
const PERCH = {
  head: {x: -146, y: -3, when: ["not-tenths:0", "not-tenths:1", "not-tenths:2", "not-tenths:3", "not-tenths:9", "not-tenths:10", "not-compacting"]},
  cap: {x: -146, y: 1, when: ["tenths:9", "not-compacting"]},
  // At ten tenths the cap is still on, with the broom beside it: the same perch as an entry of its own, since a
  // condition holds no "or".
  broom: {x: -146, y: 1, when: ["tenths:10", "not-compacting"]},
  cairn: {x: -257, y: 32, when: ["not-tenths:4", "not-tenths:5", "not-tenths:6", "not-tenths:7", "not-tenths:8", "not-tenths:9", "not-tenths:10"]},
};
// The visitor's frame: room for it 20 points right of its feet's point as it comes out, and for its wings.
const VW = 44, VH = 24, VOX = 11, VOY = 18;

// The drawing at frame k of the visit, in a canvas at its feet's point, with `rim` the canvas that cuts away what lies
// behind the crag's edge while it stands at RIM.
function visitDrawing(k, c, rim, T) {
  const left = c, right = mirrored(c);
  const flap = (n) => ["up", "level", "down", "level"][n % 4];
  // Out from behind the edge, gliding, then flapping and gliding by turns down to the perch.
  if (k < VISIT.fly) return flyingRaven(shifted(rim, RAVEN_HIDE - RAVEN_GLIDE * k, 0), T, "level");
  if (k < VISIT.land) return flyingRaven(left, T, (k - VISIT.fly) % 16 < 8 ? flap(k - VISIT.fly) : "level");
  if (k < VISIT.sit) return flyingRaven(left, T, "land");
  // It sits: looks about, flicks its tail, looks back at the crag and calls to the ledge twice, then turns round.
  if (k < VISIT.turn) {
    const s = k - VISIT.sit;
    const pose = (s >= 20 && s < 24) ? "flick" : (s >= 40 && s < 60) ? "back"
      : (s >= 70 && s < 72) || (s >= 74 && s < 76) ? "call" : "sit";
    return sittingRaven(left, T, pose);
  }
  if (k < VISIT.rise) return sittingRaven(right, T, "sit");
  if (k < VISIT.back) return flyingRaven(right, T, "land");
  if (k < VISIT.home) return flyingRaven(right, T, (k - VISIT.back) % 12 < 8 ? flap(k - VISIT.back) : "level");
  if (k < VISIT.gone) return flyingRaven(mirrored(shifted(rim, RAVEN_GLIDE * (k - VISIT.home + 1), 0)), T, "level");
}

// A canvas drawn mirrored about x = 0, and one drawn moved by (dx, dy).
function mirrored(c) {
  return {box: (x0, y0, x1, y1, ink) => c.box(-x1, y0, -x0, y1, ink)};
}
function shifted(c, dx, dy) {
  return {box: (x0, y0, x1, y1, ink) => c.box(x0 + dx, y0 + dy, x1 + dx, y1 + dy, ink)};
}
// A canvas of boxes on whole pixels, at the scene's point (X, Y), that draws only the pixels whose middle `shows`.
// Each box is cut row by row into the runs that show.
function cutBy(c, X, Y, shows) {
  return {
    box(x0, y0, x1, y1, ink) {
      for (let y = y0; y < y1; y++) {
        let from = null;
        for (let x = x0; x <= x1; x++) {
          const on = x < x1 && shows(X + x + 0.5, Y + y + 0.5);
          if (on && from === null) from = x;
          if (!on && from !== null) { c.box(from, y, x, y + 1, ink); from = null; }
        }
      }
    },
  };
}

// ---- the fox ----

// Where it goes: its feet's row on the far range, and its nose's x as it comes out from behind the nearest range's
// shoulder, as it stands to sniff, and as it goes behind the next one (x from the right edge, negative leftward).
const FOX = {y: 24, out: -380, stop: -400, behind: -421, fps: 6};
// It starts this far right of FOX.out, wholly behind the shoulder, and goes this far left of FOX.behind, wholly gone.
const FOX_HIDE = 20, FOX_GONE = 27;
// The trot: [frames of each part], at FOX.fps, a point a frame while it moves. Its event lasts 20 s.
const TROT = {out: FOX_HIDE, cross: FOX.out - FOX.stop, stop: 24, on: FOX.stop - FOX.behind, behind: FOX_GONE};
// Its drawings, facing left, its nose's column at x 0 and its feet's row at y 0, top row first: the body and tail
// (R rust, L its white chest and tail tip, D its dark ears, nose and legs), then each of its legs' poses.
const FOX_BODY = {
  trot: [".D.........", "DRRRRRR....", ".LRRRRRRRRL"],
  sniff: ["...........", ".DRRRRR....", "DRLRRRRRRRL"],
  look: ["D.D........", "RRRRRRR....", ".LRRRRRRRRL"],
};
const FOX_LEGS = [
  ["D...D.D..D.", ".D..D..D.D."],
  ["..DD...DD..", "..DD...DD.."],
  ["..D.D.D..D.", ".D...DD...D"],
  ["..DD...DD..", "..DD...DD.."],
];
const FOX_STAND = ["..D.D..D.D.", "..D.D..D.D."];

function drawFox(c, F, body, legs, dx) {
  const rows = [...FOX_BODY[body], ...legs];
  const ink = {R: F.rust, L: F.light, D: F.dark};
  rows.forEach((row, r) => {
    const y = rows.length - 1 - r;
    for (let x = 0; x < row.length; x++) if (ink[row[x]]) c.box(x + dx, y, x + dx + 1, y + 1, ink[row[x]]);
  });
}

function neighbourParts(t, ctx, fells) {
  const {T} = ctx.I;
  const raven = flip(t, "raven", "tor", 20, 12, 9, 11, 74, (k, c) => {
    const pose = (k >= 18 && k < 20) || (k >= 22 && k < 24) ? "flick" : k >= 40 && k < 54 ? "back"
      : (k >= 60 && k < 62) || (k >= 64 && k < 66) || (k >= 67 && k < 69) ? "call" : "sit";
    sittingRaven(c, T, pose);
  }, {fps: 6});

  // The visit: one book, the whole 30 s once, held on its last drawing, which is empty.
  t.schedule("raven", {salt: 43, slotSeconds: 1200, chance: 1, seconds: 30, when: {sun: "day", windBelow: 9}});
  // What of it shows while it stands at RIM: the pixels left of the crag's edge.
  const edgeX = (y) => CRAG.x1 + (CRAG.x0 - CRAG.x1) * (y - CRAG.y1) / (CRAG.y0 - CRAG.y1);
  t.flipbook("ravenVisit", "tor", VW, VH, VISIT.gone + 1, (k, f) => {
    if (k >= VISIT.gone) return;
    const c = canvas(f, VOX, VOY, VW, VH);
    visitDrawing(k, c, cutBy(c, RIM.x, RIM.y, (x, y) => x < edgeX(y)), T);
  }, {fps: RAVEN_FPS, hold: true});
  const spot = (name, x, y) => t.place(name, {x: Math.round(-x + VOX), y: Math.round(y + VOY), fromRight: true});
  spot("ravenRim", RIM.x, RIM.y);
  const s = (k) => k / RAVEN_FPS;
  const visitors = Object.entries(PERCH).map(([name, p], i) => {
    const id = "raven" + name[0].toUpperCase() + name.slice(1);
    spot(id, p.x, p.y);
    // Loops side by side differ (check M5); none is seen to loop, since the book is empty long before.
    t.track(id, 570 - 7 * i, [
      {t: 0, place: "ravenRim"}, {t: s(VISIT.fly), place: "ravenRim"}, {t: s(VISIT.sit - 1), place: id},
      {t: s(VISIT.back - 1), place: id}, {t: s(VISIT.home), place: "ravenRim"},
    ]);
    return {id, sprite: "ravenVisit", track: id, schedule: "raven", when: p.when};
  });

  // The fox: one book, the whole crossing once. While it comes out and while it goes behind it stands still on its
  // track and its book moves it a point a drawing, cut by the nearest range's ridge as the plate draws it; between,
  // its track carries it and its book trots on the spot.
  t.schedule("fox", {salt: 44, slotSeconds: 1800, chance: 1, seconds: 20, when: {sun: "low"}});
  const F = inkSet(t, sky, "fox", foxInks(ctx));
  const ridge = fells.ridges[fells.ridges.length - 1];
  const FW = FOX_HIDE + FOX_GONE + 14, FH = 7, FOX_OX = FOX_GONE + 1, FOX_OY = 6;
  const end = TROT.out + TROT.cross + TROT.stop + TROT.on + TROT.behind;
  t.flipbook("fox", "fox", FW, FH, end + 1, (k, f) => {
    if (k >= end) return;
    const c = canvas(f, FOX_OX, FOX_OY, FW, FH);
    const legs = FOX_LEGS[k % 4];
    const behind = (X) => cutBy(c, X, FOX.y, (x, y) => y > ridge(x));
    let n = k;
    if (n < TROT.out) return drawFox(behind(FOX.out), F, "trot", legs, FOX_HIDE - n);
    n -= TROT.out;
    if (n < TROT.cross) return drawFox(c, F, "trot", legs, 0);
    n -= TROT.cross;
    if (n < TROT.stop) {
      // It stops, sniffs the snow, lifts its head and looks out toward us, and trots on.
      const body = n < 4 ? "trot" : n < 14 ? "sniff" : n < 22 ? "look" : "trot";
      return drawFox(c, F, body, FOX_STAND, 0);
    }
    n -= TROT.stop;
    if (n < TROT.on) return drawFox(c, F, "trot", legs, 0);
    n -= TROT.on;
    return drawFox(behind(FOX.behind), F, "trot", legs, -(n + 1));
  }, {fps: FOX.fps, hold: true});
  const foxSpot = (name, x) => t.place(name, {x: Math.round(-x + FOX_OX), y: FOX.y + FOX_OY, fromRight: true});
  foxSpot("foxOut", FOX.out);
  foxSpot("foxStop", FOX.stop);
  foxSpot("foxBehind", FOX.behind);
  const at = (frames) => frames / FOX.fps;
  const k1 = TROT.out, k2 = k1 + TROT.cross, k3 = k2 + TROT.stop, k4 = k3 + TROT.on;
  t.track("fox", 540, [
    {t: 0, place: "foxOut"}, {t: at(k1), place: "foxOut"}, {t: at(k2), place: "foxStop"}, {t: at(k3), place: "foxStop"},
    {t: at(k4), place: "foxBehind"},
  ]);

  return {life: [raven.item("raven", RAVEN.x, RAVEN.y), ...visitors, {id: "fox", sprite: "fox", track: "fox", schedule: "fox"}]};
}

// The fox's inks: its rust, its dark and its white, taken most of the way into the mist of the far range it crosses,
// as the range's own snow is at that height (sky.js, the ranks' inks).
function foxInks(ctx) {
  const {pale, mix, at} = ctx.sky;
  const HORIZON_ROW = 1 - ctx.HORIZON;
  const fog = (e) => at(e, HORIZON_ROW - FOX.y / 760);
  const hazed = (c, f) => {
    const own = pale(c, HORIZON_ROW - FOX.y / 600, 0.54, 0.9);
    return (e) => mix(own(e), fog(e), f);
  };
  return [["rust", hazed([0.80, 0.40, 0.18], 0.5)], ["dark", hazed([0.26, 0.20, 0.24], 0.5)], ["light", hazed([0.95, 0.93, 0.90], 0.55)]];
}
