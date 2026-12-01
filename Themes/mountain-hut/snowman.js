// The snowman that grows with the context, a part for each tenth, the snow lantern beside it, and the script that
// builds it. The snowman stands on the snow below the door, at the place `snowman`'s left (routine.js: he stands at
// 133 from the right edge, his feet on row -28, facing left, so the snowman is between 154 and 137 on that row).
//
// The parts, in the order the tenths bring them: a small ball, the ball rolled large (the base), the middle ball, the
// head, coal eyes and buttons, the carrot, stick arms, the scarf, a cap like his own, a broom. Each tenth n has
// two plates in `land`, as Deepwood's woodpile has (wood.js, `logs<n>` and `top<n>`): `snowman<n>`, the parts before
// it, and `part<n>`, the part it brings, drawn over them, both shown while `tenths:<n>` holds. The script `build`,
// which a new tenth starts, hides the `part<n>` plates at once and shows them again when he lays the part, so the new
// part is on the snowman only from then. When the script does not play (the first reading, a tenth dropped while
// another script has him, several at once) the part simply stands there.
//
// Everything is drawn in the scene's coordinates: x from the window's right edge (negative leftward), y up from the
// horizon. The snowman faces us, lit from the left as the hut and his things are, his carrot toward where he stands.

const SNOWMAN = {x: -145.5, foot: -28};
// The three balls: their middles and radii.
const BALLS = {
  base: {x: -145, y: -22, rx: 8, ry: 6},
  middle: {x: -145.5, y: -13, rx: 5.5, ry: 4.6},
  head: {x: -145.5, y: -4.8, rx: 4, ry: 3.6},
};
// What stands on the base is drawn a point lower than the numbers in its part say, so that the cap stays clear of the
// doorstep's foot behind it (rows 2...4) instead of touching it.
const SET = 1;
// A canvas that draws everything `dy` lower.
const lowered = (c, dy) => ({
  box: (x0, y0, x1, y1, ink) => c.box(x0, y0 - dy, x1, y1 - dy, ink),
  ellipse: (x, y, rx, ry, ink) => c.ellipse(x, y - dy, rx, ry, ink),
  poly: (pts, ink) => c.poly(pts.map(([x, y]) => [x, y - dy]), ink),
});
// The snow lantern: a cone of snowballs left of the snowman, its opening toward us (its light is the lights layer's).
const LANTERN = {x: -172, foot: -27};
const LANTERN_ROWS = [
  "....LSD....",
  "...LSSSD...",
  "..LSDKLSD..",
  "..SSDKSSD..",
  ".LSDHHHLSD.",
  ".SSDHHHSSD.",
  "LSDKLSDKLSD",
  "SSDKSSDKSSD",
  ".DDDDDDDDD.",
];

// His cap's colours, copied by hand from Sources/CozyCore/Man/ManPalette.swift (the theme cannot read his palette):
// its shade, base and light, and its spots, by day and by night, blended over the sun's elevation as manInk does.
const MAN_CAP = {
  day: {cap: ["#5d93d8", "#86b8f2", "#b8d8fb"], spot: ["#ffffff"], outline: ["#1d2550"]},
  night: {cap: ["#18214e", "#23306e", "#34438c"], spot: ["#ffe866"], outline: ["#0f1430"]},
};
function capInk(ramp, k) {
  const day = sky.rgb(MAN_CAP.day[ramp][k]), night = sky.rgb(MAN_CAP.night[ramp][k]);
  const twilight = mixc(night, day, 0.72);
  return (e) => {
    if (e <= -12) return night;
    if (e < -4) return mixc(night, twilight, (e + 12) / 8);
    if (e <= 4) return twilight;
    if (e < 10) return mixc(twilight, day, (e - 4) / 6);
    return day;
  };
}

// A crisp line of whole pixels from (x0, y0) to (x1, y1), a box a pixel, for the sticks and the broom's handle.
function pixelLine(c, x0, y0, x1, y1, ink) {
  const n = Math.max(Math.abs(x1 - x0), Math.abs(y1 - y0));
  for (let k = 0; k <= n; k++) {
    const x = Math.round(x0 + (x1 - x0) * k / n), y = Math.round(y0 + (y1 - y0) * k / n);
    c.box(x, y, x + 1, y + 1, ink);
  }
}

// A ball of snow: a dark key under its lower right, its body, the shade on its right and under it, and its lit side
// at the upper left.
function snowBall(c, b, S) {
  c.ellipse(b.x + 0.6, b.y - 0.4, b.rx + 0.4, b.ry + 0.3, S.deep);
  c.ellipse(b.x, b.y, b.rx, b.ry, S.shade);
  c.ellipse(b.x - b.rx * 0.18, b.y + b.ry * 0.14, b.rx * 0.8, b.ry * 0.8, S.snow);
  c.ellipse(b.x - b.rx * 0.38, b.y + b.ry * 0.36, b.rx * 0.38, b.ry * 0.34, S.lit);
}

// The upper half of an ellipse, as a polygon.
function dome(c, cx, cy, rx, ry, ink) {
  const pts = [];
  for (let k = 0; k <= 16; k++) pts.push([cx - rx * Math.cos(k / 16 * Math.PI), cy + ry * Math.sin(k / 16 * Math.PI)]);
  c.poly(pts, ink);
}

// The parts, each drawn over what is before it.
const SNOWMAN_PARTS = [
  // 1. A small ball, lying in the snow where the base will stand, the snow trodden round it.
  (c, S) => {
    c.ellipse(-143, SNOWMAN.foot + 0.4, 10, 1.6, S.trod);
    snowBall(c, {x: -146, y: SNOWMAN.foot + 2.6, rx: 2.8, ry: 2.4}, S);
  },
  // 2. The ball rolled large: the base, its shadow on the snow to the right.
  (c, S) => {
    c.ellipse(-140, SNOWMAN.foot + 0.6, 9, 1.6, S.deep);
    snowBall(c, BALLS.base, S);
  },
  // 3. The middle ball on the base, a shade where it sits.
  (c, S) => {
    c.ellipse(BALLS.middle.x + 0.6, BALLS.base.y + BALLS.base.ry - 0.8, BALLS.middle.rx, 1.4, S.shade);
    snowBall(c, BALLS.middle, S);
  },
  // 4. The head.
  (c, S) => {
    c.ellipse(BALLS.head.x + 0.5, BALLS.middle.y + BALLS.middle.ry - 0.6, BALLS.head.rx - 0.4, 1.1, S.shade);
    snowBall(c, BALLS.head, S);
  },
  // 5. Coal: two eyes on the head, three buttons down the middle ball.
  (c, S) => {
    c.box(-148, -4, -147, -2, S.coal);
    c.box(-144, -4, -143, -2, S.coal);
    for (const y of [-11, -13.5, -16]) c.box(-146, Math.round(y), -145, Math.round(y) + 1, S.coal);
  },
  // 6. The carrot, out toward where he stands.
  (c, S) => {
    c.poly([[-145, -6.4], [-145, -4.6], [-138, -5.8]], S.carrot);
    c.poly([[-145, -6.4], [-145, -5.6], [-138, -5.8]], S.carrotShade);
  },
  // 7. Stick arms out of the middle ball, each with a twig at its hand.
  (c, S) => {
    pixelLine(c, -151, -12, -157, -7, S.stick);
    pixelLine(c, -156, -8, -158, -9, S.stick);
    pixelLine(c, -156, -8, -157, -5, S.stickLit);
    pixelLine(c, -141, -12, -136, -8, S.stick);
    pixelLine(c, -137, -9, -135, -10, S.stick);
    pixelLine(c, -137, -9, -136, -6, S.stickLit);
  },
  // 8. The scarf round his neck, its end hanging down his front on the right, fringed.
  (c, S) => {
    c.box(-150, -9, -141, -7, S.scarf);
    c.box(-150, -9, -141, -8, S.scarfShade);
    c.box(-149, -7, -144, -6, S.scarfLit);
    c.box(-143, -14, -141, -9, S.scarf);
    c.box(-142, -14, -141, -9, S.scarfShade);
    c.box(-143, -15, -142, -14, S.scarfLit);
    c.box(-141, -15, -140, -14, S.scarfShade);
  },
  // 9. A cap like his own: a round dome in his blue with its stars, a dark rim, sat on the head.
  (c, S) => {
    dome(c, -145.5, -1, 5.4, 3.6, S.capLine);
    dome(c, -145.5, -1, 4.4, 2.6, S.cap);
    dome(c, -146.6, -0.4, 2.6, 1.6, S.capLit);
    c.box(-144, -1, -141, 1, S.capShade);
    c.box(-151, -2, -140, -1, S.capLine);
    c.box(-150, -1, -141, 0, S.capShade);
    c.box(-147, 0, -146, 1, S.spot);
    c.box(-144, 1, -143, 2, S.spot);
  },
  // 10. A broom in his far hand, its twigs up, its handle down to the snow.
  (c, S) => {
    pixelLine(c, -157, -27, -158, -4, S.stick);
    c.poly([[-159.5, -4], [-156.5, -4], [-153.5, 4], [-162.5, 4]], S.straw);
    c.poly([[-157.5, -4], [-156.5, -4], [-153.5, 4], [-156.5, 4]], S.strawShade);
    for (const x of [-161, -159, -157]) pixelLine(c, x + 1, -2, x, 3, S.strawShade);
    c.box(-160, -4, -156, -2, S.stick);
  },
];

function snowmanParts(t, ctx) {
  const {snowy} = ctx.I;
  const {pale} = ctx.sky;
  const dim = (c) => pale(c, 0.62, 0.03, 0.9);
  const S = inkSet(t, sky, "snowman", [
    ["lit", snowy([1.10, 1.10, 1.12], 0.62, 0.03)], ["snow", snowy([0.96, 0.98, 1.05], 0.62, 0.03)],
    ["shade", snowy([0.66, 0.75, 0.94], 0.62, 0.03)], ["deep", snowy([0.46, 0.56, 0.84], 0.62, 0.03)],
    ["trod", snowy([0.80, 0.86, 0.98], 0.62, 0.03)],
    ["coal", dim([0.10, 0.10, 0.16])],
    ["carrot", dim([0.98, 0.50, 0.14])], ["carrotShade", dim([0.72, 0.30, 0.12])],
    ["stick", dim([0.36, 0.25, 0.24])], ["stickLit", dim([0.56, 0.40, 0.30])],
    ["scarf", dim([0.84, 0.20, 0.20])], ["scarfShade", dim([0.52, 0.12, 0.18])], ["scarfLit", dim([0.96, 0.40, 0.32])],
    ["straw", dim([0.86, 0.68, 0.34])], ["strawShade", dim([0.58, 0.42, 0.24])],
    ["capShade", capInk("cap", 0)], ["cap", capInk("cap", 1)], ["capLit", capInk("cap", 2)],
    ["spot", capInk("spot", 0)], ["capLine", capInk("outline", 0)],
    ["hole", dim([0.20, 0.20, 0.32])],
  ]);

  // Every plate covers the snowman's box with its broom and its shadow, in the scene's coordinates.
  const X0 = -164, X1 = -132, TOP = 6, FOOT = -31;
  const plate = (name) => stand(t, name, "snowman", X1 - X0, TOP - FOOT, -X0, TOP);
  const items = [];
  for (let n = 1; n <= 10; n++) {
    const before = plate("snowman" + n);
    // Before the first part there is only the snow he has trodden where it will stand.
    if (n === 1) before.c.ellipse(-143, SNOWMAN.foot + 0.4, 10, 1.6, S.trod);
    const draw = (k, c) => SNOWMAN_PARTS[k](k < 2 ? c : lowered(c, SET), S);
    for (let k = 0; k < n - 1; k++) draw(k, before.c);
    const part = plate("part" + n);
    draw(n - 1, part.c);
    items.push(before.item("snowman" + n, 0, 0, {when: ["tenths:" + n]}), part.item("part" + n, 0, 0, {when: ["tenths:" + n]}));
  }

  // The snow lantern, a plate of its own beside the snowman, there whatever the tenths.
  const LW = LANTERN_ROWS[0].length, LH = LANTERN_ROWS.length;
  const lantern = t.plate("lantern", "snowman", LW, LH);
  {
    const ink = {L: S.lit, S: S.snow, D: S.shade, K: S.deep, H: S.hole};
    LANTERN_ROWS.forEach((row, y) => {
      for (let x = 0; x < LW; x++) if (ink[row[x]]) lantern.box(x, y, 1, 1, ink[row[x]]);
    });
  }
  items.unshift({id: "lantern", plate: "lantern", anchor: {x: -LANTERN.x, y: LANTERN.foot + LH, fromRight: true}});

  // The build: the new part leaves the snowman at once, he goes on with what he was doing for a second, walks to the
  // snowman and works at it, reaching to it in `light`, then holds the part out in `point`: a small lump of it (snow
  // for a ball, coal, the carrot, a stick, the scarf, the cap, straw) shows at his hand and goes to its place in two
  // drawings, and on the tick it gets there the part stands on the snowman; then he looks at it. Every step after the
  // first names the place, as Deepwood's chop does, so that with the window's motion still the part is shown only when
  // the script's time has run, not at a place he is not at. He stands at one spot for every part (a step has no
  // `when`, so it cannot stand him higher for the head and the cap), so the lump goes up from his hand to them
  // (ruling, judge 3).
  const PARTS = Array.from({length: 10}, (_, i) => "part" + (i + 1));
  const lumps = lumpBooks(t, S);
  t.script("build", [
    {seconds: 1, hide: PARTS},
    {seconds: 3, place: "snowman", pose: "light", facingRight: false},
    {seconds: LUMP.ticks / 24, place: "snowman", pose: "point", facingRight: false, show: lumps.ids},
    {seconds: 0.8, place: "snowman", pose: "point", facingRight: false, show: PARTS},
    {seconds: 1, place: "snowman", pose: "look", facingRight: false},
  ], {starts: "tenth"});

  // The toppling (the script `grill`, which the engine starts at a compaction): he pushes the snowman over from where
  // he stands at its right, every snowman plate is hidden on that step, and the balls that stood roll down the slope
  // and out under the window's lower edge. Then he goes up to the crest and looks down the slope after them, the step
  // the engine holds while the compaction lasts.
  const balls = rollingBalls(t, S);
  const PLATES = Array.from({length: 10}, (_, i) => "snowman" + (i + 1));
  // He comes to his spot beside it, steps nearer, and pushes with his braced hand on its base; then he stays and
  // watches the balls go for a while before he walks up after them.
  t.script("grill", [
    {seconds: 0.3, place: "snowman", pose: "stand", facingRight: false},
    {seconds: 1, place: "snowmanPush", pose: "brace", facingRight: false, hide: [...PLATES, ...PARTS], show: balls.ids},
    {seconds: 2.5, place: "snowmanPush", pose: "look", facingRight: false},
    {seconds: 4, place: "skis", pose: "look", facingRight: false},
  ]);

  return {items, balls: balls.items, front: lumps.items};
}

// ---- the lump in his hand ----
// For each tenth a book in `front` (shown only while that tenth holds): the part's lump at his hand while he holds it
// out in `point`, facing left from `snowman`, then two drawings on the way to the part's place, then nothing, held.
// LUMP.hand is his hand in scene coordinates; LUMP.to the middle of each part as the plates draw it.
const LUMP = {fps: 8, ticks: 12, hand: [-137, -12], to: [
  [-146, -25], [-145, -22], [-145.5, -14], [-145.5, -6], [-145.5, -4.5], [-141, -6.5], [-138, -11], [-145.5, -9],
  [-145.5, -1], [-156, -2],
]};

function lumpBooks(t, S) {
  const X0 = -164, X1 = -128, TOP = 6, FOOT = -30;
  // The lump of part n at (x, y): a small ball of snow for the balls, and the part's own stuff for the rest.
  const lump = (c, n, x, y) => {
    const X = Math.round(x), Y = Math.round(y);
    if (n <= 4) {
      c.ellipse(X + 0.4, Y - 0.3, 2.2, 2, S.deep);
      c.ellipse(X, Y, 1.9, 1.8, S.snow);
      c.box(X - 1, Y, X, Y + 1, S.lit);
    } else if (n === 5) {
      c.box(X - 1, Y - 1, X + 1, Y + 1, S.coal);
    } else if (n === 6) {
      c.poly([[X - 2, Y - 1], [X - 2, Y + 1], [X + 2, Y]], S.carrot);
    } else if (n === 7) {
      c.box(X - 2, Y, X + 2, Y + 1, S.stick);
      c.box(X + 1, Y + 1, X + 2, Y + 2, S.stick);
    } else if (n === 8) {
      c.box(X - 2, Y - 1, X + 1, Y + 1, S.scarf);
      c.box(X - 2, Y - 1, X + 1, Y, S.scarfShade);
    } else if (n === 9) {
      c.box(X - 2, Y - 1, X + 2, Y + 1, S.cap);
      c.box(X - 2, Y - 1, X + 2, Y, S.capLine);
    } else {
      c.box(X - 1, Y - 2, X + 1, Y + 2, S.straw);
      c.box(X, Y - 2, X + 1, Y + 2, S.strawShade);
    }
  };
  const items = [], ids = [];
  const drawings = LUMP.ticks / (24 / LUMP.fps);
  LUMP.to.forEach((to, i) => {
    const n = i + 1, id = "lump" + n;
    const book = flip(t, id, "snowman", X1 - X0, TOP - FOOT, -X0, TOP, drawings + 1, (k, c) => {
      if (k >= drawings) return;
      // Two drawings at his hand, then a third and two thirds of the way.
      const u = Math.max(0, k - (drawings - 3)) / 3;
      lump(c, n, LUMP.hand[0] + (to[0] - LUMP.hand[0]) * u, LUMP.hand[1] + (to[1] - LUMP.hand[1]) * u);
    }, {fps: LUMP.fps, hold: true});
    items.push(book.item(id, 0, 0, {hidden: true, when: ["tenths:" + n]}));
    ids.push(id);
  });
  return {items, ids};
}

// ---- the toppling ----
// Each ball that stood rolls on a track of its own, from where it comes to lie on the snow down to under a full
// screen's lower edge, each at its own pace (the base heaviest and fastest, the head slowest), so that no two meet.
// A track's places count as given (only the man's graph holds places inside the window), so each ends at a place of
// its own under any window's lower edge (its box's top at y -380 or lower), which no step, key or path sends him to. A key is [x, y, t]: the ball's foot
// in the scene's coordinates and the second it is there; a second key at the same spot holds it there.
//
// The lines, measured on the whole frame at 960 x 600 and at full screen (task-15's report), keep clear of every rock
// and of the gates' crosses, and roll over the small stones, tufts and twigs, as a ball would. The base goes down-left
// across the ski course, between the second gate and the twigs, left of the third and fourth gates and over the bump's
// drift, and under 960 x 600's edge on, left of the small stone below it. The middle ball lands left of the base, in front
// of the snow lantern, and rolls straight down between the small stone and the third gate, right of the fourth, and
// then round the left of the two rocks a full screen shows under it. The head is thrown farthest, lands beyond them
// both, and follows the base's line. Pushed from his side, everything goes left. The head is the slowest and is under
// 960 x 600's edge about 12.6 s after the push.
const ROLL = {
  base: {ball: BALLS.base, from: {x: -145, y: -22}, keys: [
    [-145, -28, 0], [-171, -60, 1.5], [-176, -100, 3.3], [-197, -118, 4.3], [-197, -216, 8.5], [-240, -300, 12.2],
    [-248, -420, 17.4]]},
  middle: {ball: BALLS.middle, from: {x: BALLS.middle.x, y: BALLS.middle.y - SET}, fall: 0.5, keys: [
    [-168, -31, 0], [-168, -31, 1.4], [-157, -70, 3.6], [-156, -150, 7.6], [-157, -185, 9.35], [-170, -215, 10.85],
    [-172, -262, 13.2], [-200, -306, 15.4], [-202, -420, 21.1]]},
  head: {ball: BALLS.head, from: {x: BALLS.head.x, y: BALLS.head.y - SET}, fall: 0.6, keys: [
    [-178, -32, 0], [-178, -32, 1.6], [-184, -104, 5.6], [-185, -150, 8.2], [-192, -175, 9.7], [-192, -216, 12.0],
    [-235, -300, 16.8], [-243, -420, 23.6]]},
};
// How many drawings a whole turn of a ball is cut into: a turn of the base is about 50 points of its way, two seconds
// at its pace, so its flecks step about eight times a second.
const TURN = 16;

function rollingBalls(t, S) {
  const items = [], ids = [];
  ["base", "middle", "head"].forEach((name, i) => {
    const r = ROLL[name], b = r.ball, keys = r.keys;
    const [lx, ly] = keys[0];
    // Where the ball stood, from the foot it comes to lie on.
    const sx = r.from.x - lx, sy = r.from.y - (ly + b.ry);
    const fall = r.fall || 0;
    // Its foot at second s along the track, linear between the keys as the engine moves it.
    const at = (s) => {
      let k = 0;
      while (k + 1 < keys.length && keys[k + 1][2] <= s) k++;
      const a = keys[k], z = keys[Math.min(k + 1, keys.length - 1)];
      const f = z[2] > a[2] ? Math.min(1, Math.max(0, (s - a[2]) / (z[2] - a[2]))) : 0;
      return [a[0] + (z[0] - a[0]) * f, a[1] + (z[1] - a[1]) * f];
    };
    const end = keys[keys.length - 1][2];
    const frames = Math.ceil(end * 24) + 1;
    // The way rolled up to each tick, which turns the ball.
    const rolled = [0];
    for (let k = 1; k < frames; k++) {
      const p = at((k - 1) / 24), q = at(k / 24);
      rolled.push(rolled[k - 1] + Math.hypot(q[0] - p[0], q[1] - p[1]));
    }
    // The frame: the foot at (0, 0) of the canvas, room for the ball where it stood and where it lies.
    const pad = 2;
    const x0 = Math.floor(Math.min(0, sx) - b.rx - pad), x1 = Math.ceil(Math.max(0, sx) + b.rx + pad);
    const y1 = Math.ceil(Math.max(0, sy) + 2 * b.ry + pad);
    const W = x1 - x0, H = y1 + pad, ox = -x0, oy = y1;
    const fallTicks = Math.round(fall * 24);
    const id = "ball" + (i + 1);
    t.flipbook(id, "snowman", W, H, frames, (k, f) => {
      if (k >= frames - 1) return;
      const c = canvas(f, ox, oy, W, H);
      if (k < fallTicks) {
        // Falling from where it stood: sideways at an even pace, down faster and faster.
        const u = k / fallTicks;
        snowBall(c, {x: sx * (1 - u), y: b.ry + sy * (1 - u * u), rx: b.rx, ry: b.ry}, S);
        return;
      }
      const ball = {x: 0, y: b.ry, rx: b.rx, ry: b.ry};
      snowBall(c, ball, S);
      // Two flecks of trodden snow on its face that come over its top toward us and go under it as it rolls.
      const step = Math.floor((rolled[k] / b.rx) / (2 * Math.PI) * TURN) % TURN;
      const turn = step / TURN * 2 * Math.PI;
      const w = name === "head" ? 1 : 2;
      [[0, -0.3], [Math.PI, 0.35], [Math.PI / 2, 0.05]].forEach(([phase, across]) => {
        const a = Math.PI / 2 - turn - phase;
        if (Math.cos(a) < 0.2) return;
        const fx = Math.round(ball.x + across * b.rx - w / 2), fy = Math.round(ball.y + 0.7 * b.ry * Math.sin(a));
        c.box(fx, fy, fx + w, fy + 1, S.shade);
      });
    }, {fps: 24, hold: true});
    const place = (k) => "roll" + (i + 1) + String.fromCharCode(97 + k);
    const placed = {};
    const track = keys.map(([x, y, s], k) => {
      const key = x + "," + y;
      if (!placed[key]) {
        placed[key] = place(Object.keys(placed).length);
        t.place(placed[key], {x: Math.round(-x + ox), y: Math.round(y + oy), fromRight: true});
      }
      return {t: s, place: placed[key]};
    });
    // Loops side by side differ (check M5): the three are never seen loop, since each holds an empty drawing long
    // before its track comes round.
    t.track(id, 600 - 10 * i, track);
    // A ball rolls only if its part stood, which its condition says; it is read as the push sets the balls going,
    // and each then runs its course out under the lower edge, though the compaction end and the tenths fall to none
    // while it rolls, and after the grill is let go.
    const when = ["not-tenths:0", "not-tenths:1", "not-tenths:2", "not-tenths:3"].slice(0, i + 2);
    items.push({id, sprite: id, track: id, hidden: true, when, runsItsCourse: true});
    ids.push(id);
  });
  return {items, ids};
}
