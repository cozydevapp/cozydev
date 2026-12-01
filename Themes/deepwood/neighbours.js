// The neighbours: the owl in her hole in the right-hand trunk. By day she sleeps with her eyes shut, at night they are
// open, and while the round window is lit at night she turns her head toward it. Now and then at night she blinks and
// looks about: a small book on a quiet schedule, two seconds every two minutes. Now and then by day a squirrel comes
// round the same trunk's edge under the crown, runs down it in bursts, stops over the owl's hole, turns and runs up and
// round the edge again: a book played once on its own schedule.

// The owl's spot in the trunk, from the right edge and up from the horizon, and her plate's size and origin.
const OWL = {x: -17, y: 82, W: 20, H: 24, ox: 10, oy: 20};
const OWL_FPS = 8;

// The hole and the owl in it, in a canvas whose origin is the hole's foot. `eyes` is "shut", "half" or "open"; `turn`
// moves her face left (toward the round window) by that many points, and `look` her pupils.
function drawOwl(c, N, eyes, turn, look) {
  // The hole: a lip of lit bark round a dark hollow, deeper at its top.
  c.ellipse(0, 10, 7, 9, N.lip);
  c.ellipse(0, 10.5, 5.8, 7.8, N.hole);
  // Her head and shoulders fill the hollow's lower part; her ear tufts stand up into the dark.
  const f = turn, h = turn / 2;
  c.ellipse(h, 7.5, 4.6, 6, N.owlDark);
  c.ellipse(h, 7.5, 3.8, 5.4, N.owl);
  c.poly([[h - 4.4, 10.2], [h - 3.8, 15.2], [h - 1.4, 12.4]], N.owl);
  c.poly([[h + 4.4, 10.2], [h + 3.8, 15.2], [h + 1.4, 12.4]], N.owl);
  for (const [x, y] of [[-2, 4], [1, 3.5], [-0.5, 5.5], [2, 5]]) c.box(h + x, y, h + x + 1, y + 1, N.owlDark);
  for (const x of [-2.2 + f, 2.2 + f]) {
    if (eyes === "open") {
      c.ellipse(x, 9.5, 1.7, 1.7, N.eye);
      c.box(x - 0.5 + look, 9, x + 0.5 + look, 10, N.owlDark);
    } else if (eyes === "half") {
      c.box(x - 1.5, 9, x + 1.5, 10, N.eye);
      c.box(x - 1.5, 10, x + 1.5, 11, N.owlDark);
    } else {
      c.box(x - 1.5, 9, x + 1.5, 10, N.owlDark);
    }
  }
  c.poly([[f - 0.8, 8], [f + 0.8, 8], [f, 6.6]], N.eye);
  // The hollow's lower lip, over her breast: she sits in the trunk, not on it.
  c.poly([[-6.6, 6.2], [-4, 3.6], [0, 3], [4, 3.6], [6.6, 6.2], [6.4, 3], [3.6, 1.3], [0, 0.9], [-3.6, 1.3], [-6.4, 3]], N.lip);
  c.poly([[-5.6, 5], [-3.6, 3.6], [0, 3], [3.6, 3.6], [5.6, 5], [3.6, 4.1], [0, 3.7], [-3.6, 4.1]], N.hole);
}

// ---- the squirrel ----

// The trunk's lit edge (x from the right edge), and the squirrel's book: its box from SQ.left to the window's right
// edge, from SQ.bottom to SQ.top over the horizon. The squirrel comes and goes round the trunk as a body on a round
// trunk does: while it is on the far side the trunk hides all of it but what sticks out past the edge over the
// forest behind, then it lies in profile on the edge, then it is on the near face. It stays above SQ.bottom, clear of
// the owl's hole (whose top is at about 101) and under the crown's lowest boughs (about 198).
const SQ = {edge: -30, left: -44, bottom: 124, top: 200, fps: 6};

// One drawing of the squirrel in a canvas counting from the right edge and up from the horizon. Its body's middle is
// at (cx, cy) and its head points at `a` degrees (0 right, -90 straight down), seen in profile with its tail plumed over its back. `gait` 0 is a stretched stride, 1 a gathered one, 2 it
// clings still; `flick` 0...1 jerks the tail from its curl out straight behind; `look` lifts its head off the bark;
// `behind` keeps only what lies left of the trunk's edge, the rest being hidden by the trunk; `side` 1 puts its back on
// the left of its heading, -1 on the right, so that running up or down its back is outward and its feet on the bark.
function drawSquirrel(c, N, cx, cy, a, gait, flick, look, behind, side) {
  const r = a * Math.PI / 180, d = [Math.cos(r), Math.sin(r)], n = [-d[1] * side, d[0] * side];
  const len = gait === 0 ? 1.12 : gait === 1 ? 0.86 : 1;
  const P = (u, v) => [cx + u * d[0] + v * n[0], cy + u * d[1] + v * n[1]];
  const poly = (pts, ink) => {
    const q = behind ? clipPolygon(pts, 0, SQ.edge, -1) : pts;
    if (q.length >= 3) c.poly(q, ink);
  };
  const oval = (u, v, ru, rv, ink) => {
    const pts = [];
    for (let k = 0; k < 14; k++) {
      const t = k / 14 * 2 * Math.PI;
      pts.push(P(u + ru * Math.cos(t), v + rv * Math.sin(t)));
    }
    poly(pts, ink);
  };
  const limb = (u0, v0, u1, v1, w, ink) => {
    const du = u1 - u0, dv = v1 - v0, l = Math.hypot(du, dv) || 1, pu = -dv / l * w / 2, pv = du / l * w / 2;
    poly([P(u0 + pu, v0 + pv), P(u1 + pu, v1 + pv), P(u1 - pu, v1 - pv), P(u0 - pu, v0 - pv)], ink);
  };
  // The tail: a plume of overlapping tufts rising from the rump and arched over the back, with the bark showing
  // between, its tip curled forward; or flicked out straight behind.
  const curl = [[-5.6, 1.6, 1.5], [-7.0, 4.0, 2.0], [-6.8, 7.0, 2.5], [-4.6, 9.2, 2.6], [-1.8, 9.6, 2.2], [0.4, 8.6, 1.5]];
  const flat = [[-5.8, 1.2, 1.5], [-8.2, 2.0, 2.0], [-10.8, 3.0, 2.4], [-13.2, 4.2, 2.5], [-15.2, 5.6, 2.2], [-16.6, 7.0, 1.5]];
  const tail = curl.map((p, i) => [p[0] + (flat[i][0] - p[0]) * flick, p[1] + (flat[i][1] - p[1]) * flick, p[2]]);
  // The tail goes with the rump as the stride stretches and gathers, so the plume itself keeps its size.
  const tu = -2.8 * (len - 1);
  for (const [u, v, rr] of tail) oval(u + tu, v, rr + 0.7, rr + 0.7, N.sqDark);
  // The legs on the bark side: hind feet gripping behind, fore paws reaching ahead.
  const hind = gait === 0 ? [-7.0, -2.8] : gait === 1 ? [-2.0, -3.0] : [-4.8, -3.0];
  const fore = gait === 0 ? [7.4, -2.6] : gait === 1 ? [3.6, -3.0] : [5.0, -3.0];
  limb(-3.0 * len, -1.0, hind[0], hind[1], 1.6, N.sqDark);
  limb(2.6 * len, -1.0, fore[0], fore[1], 1.3, N.sqDark);
  // Body, rump and head outlined in the dark ink so the rust reads on the bark; the head lifts off it with `look`.
  const hu = 5.4 * len, hv = 0.6 + look;
  oval(0, 0.4, 4.4 * len, 2.8, N.sqDark);
  oval(-2.8 * len, 0.6, 2.9, 2.9, N.sqDark);
  oval(hu, hv, 3.1, 2.8, N.sqDark);
  poly([P(hu - 1.4, hv + 1.6), P(hu - 0.2, hv + 2.0), P(hu - 2.2, hv + 4.6)], N.sqDark);
  for (const [u, v, rr] of tail) oval(u + tu, v, rr, rr, N.sqTail);
  oval(0, 0.4, 3.7 * len, 2.1, N.sq);
  oval(-2.8 * len, 0.6, 2.2, 2.2, N.sq);
  oval(1.0 * len, -1.1, 2.8 * len, 0.9, N.sqLit);
  oval(hu, hv, 2.4, 2.1, N.sq);
  oval(hu + 1.0, hv - 1.0, 1.4, 0.8, N.sqLit);
  // The eye, ringed light, and the nose.
  oval(hu + 0.6, hv + 0.6, 0.9, 0.9, N.sqLit);
  oval(hu + 0.7, hv + 0.6, 0.6, 0.6, N.sqDark);
  oval(hu + 2.6, hv - 0.1, 0.5, 0.5, N.sqDark);
}

// The squirrel's run, one entry a drawing at SQ.fps: [cx, cy, heading, gait, flick, look, behind, side], or null for
// none. Its back is outward, toward the trunk's edge, its feet on the bark: side -1 heading down, 1 heading up.
// It comes round the trunk from its far side under the crown heading down: its paws and head past the edge first,
// then all of it in profile on the edge, then onto the near face. It runs down in bursts with stops between, flicks
// its tail, clings and looks out, turns round with its head sweeping toward the edge and up, runs up in bursts and goes round
// the edge again, out onto the edge and then behind the trunk, its tail last.
function squirrelRun() {
  const F = [null];
  const add = (x, y, a, gait, flick, look, behind, side) =>
    F.push([x, y, a, gait, flick, look, behind || false, side || (a < 0 ? -1 : 1)]);
  const still = (x, y, a, flicks, look) => { for (const f of flicks) add(x, y, a, 2, f, look || 0); };
  // Round the edge from behind: what sticks out past the edge, then all of it on the edge, then the near face.
  add(-27, 192, -95, 1, 0.3, 0, true); add(-30, 189, -95, 0, 0.4, 0, true); add(-33, 185, -92, 1, 0.5, 0);
  add(-30, 180, -88, 0, 0.5, 0); add(-26, 177, -88, 1, 0.4, 0); add(-22, 174, -90, 0, 0.4, 0);
  still(-21, 173, -90, [0, 0, 0.6, 0]);
  // Down in bursts.
  add(-21, 166, -90, 0, 0.5, 0); add(-21, 159, -90, 1, 0.4, 0); add(-21, 153, -90, 0, 0.3, 0);
  still(-21, 152, -90, [0, 0.6, 0, 0.6, 0]);
  add(-21, 145, -90, 1, 0.5, 0); add(-21, 140, -90, 0, 0.3, 0);
  // The stop: it clings, looks out, flicks its tail twice.
  still(-21, 139, -90, [0, 0, 0, 0], 1);
  still(-21, 139, -90, [0.6, 0, 0.6, 0], 1);
  still(-21, 139, -90, [0, 0, 0, 0, 0], 0);
  // It turns round, its head sweeping toward the edge and up, its back outward; lying level with its head to the edge
  // it rolls its back from over it to under it (as a squirrel turning on a trunk does, seen from the side), and climbs
  // with its back and tail toward the edge, the tail hanging behind it.
  add(-20, 140, -135, 1, 0.3, 0); add(-19, 141, 180, 1, 0.5, 0, false, -1); add(-19, 141, 180, 2, 0.5, 0, false, 1);
  add(-18, 142, 135, 1, 0.7, 0); add(-17, 143, 90, 2, 0.8, 0);
  still(-17, 143, 90, [0.8, 0.5, 0.8]);
  // Up in bursts.
  add(-17, 150, 90, 0, 1, 0); add(-17, 157, 90, 1, 0.9, 0); add(-17, 164, 90, 0, 1, 0);
  still(-17, 165, 90, [0.8, 0.5, 0.8]);
  // Up and round the edge: out onto the edge in profile, then behind the trunk, its tail last.
  add(-20, 171, 95, 1, 1, 0); add(-25, 176, 100, 0, 1, 0); add(-30, 180, 95, 1, 1, 0); add(-33, 184, 92, 0, 1, 0);
  add(-30, 188, 88, 1, 1, 0, true); add(-26, 191, 85, 0, 1, 0, true); add(-22, 193, 85, 1, 1, 0, true);
  while (F.length < SQ.fps * 10) F.push(null);
  return F;
}

function neighbourParts(t, ctx) {
  const {N} = ctx.I;
  const anchor = {x: Math.round(-OWL.x + OWL.ox), y: Math.round(OWL.y + OWL.oy), fromRight: true};
  const owl = (name, eyes, turn, look) => {
    const o = stand(t, name, "night", OWL.W, OWL.H, OWL.ox, OWL.oy);
    drawOwl(o.c, N, eyes, turn, look);
    return o;
  };
  const owlDay = owl("owlDay", "shut", 0, 0);
  const owlNight = owl("owlNight", "open", 0, 0);
  const owlWatching = owl("owlWatching", "open", -1.5, -0.5);

  // The blink and the look about: half shut, shut, half, open, then her head turns left, holds and comes back. Where
  // she looks as the night plate draws her the book draws nothing and the plate shows through, so its last frame is the
  // plate's eyes pixel for pixel (drawn again over the plate, the shapes' soft edges would be blended twice) and nothing
  // changes when the event ends.
  const MOVES = [
    ["half", 0, 0], ["shut", 0, 0], ["shut", 0, 0], ["half", 0, 0], ["open", 0, 0], ["open", 0, 0],
    ["open", -0.8, -0.5], ["open", -1.5, -0.5], ["open", -1.5, -0.5], ["open", -1.5, -0.5], ["open", -1.5, -0.5],
    ["open", -0.8, 0], ["open", 0, 0], ["open", 0, 0], ["open", 0, 0], ["open", 0, 0],
  ];
  t.flipbook("owlMoves", "night", OWL.W, OWL.H, MOVES.length, (k, f) => {
    const [eyes, turn, look] = MOVES[k];
    if (eyes === "open" && turn === 0) return;
    drawOwl(canvas(f, OWL.ox, OWL.oy, OWL.W, OWL.H), N, eyes, turn, look);
  }, {fps: OWL_FPS, hold: true});
  // Two seconds every two minutes at night: 1/60 of the night, in the quiet share beside the flies.
  t.schedule("owl", {salt: 33, slotSeconds: 120, chance: 1, seconds: 2, quiet: true, when: {sun: "night"}});

  // The squirrel: ten seconds about every half hour by day in dry, calm weather. Its first and last drawings are empty,
  // and the book holds its last one, so it is gone the moment it has gone round the edge.
  const SQ_W = -SQ.left, SQ_H = SQ.top - SQ.bottom;
  const run = squirrelRun();
  t.flipbook("squirrel", "night", SQ_W, SQ_H, run.length, (k, f) => {
    const e = run[k];
    if (!e) return;
    drawSquirrel(canvas(f, SQ_W, SQ.top, SQ_W, SQ_H), N, ...e);
  }, {fps: SQ.fps, hold: true});
  t.schedule("squirrel", {salt: 34, slotSeconds: 1800, chance: 1, seconds: 10, when: {sun: "day", dry: true, windBelow: 9}});

  // The deer's neck and head, which its plate in `back` leaves out (forest.js, DEER). It grazes with its head down, and
  // in one slot of a minute in five lifts it, looks, and puts it down again: two books picked by variants, a grazing
  // one of one drawing and the lift, which plays once from its slot's start and holds its last drawing, the head down
  // again. Only one of them is drawn at a time, so the deer never has two heads. They stand over everything in `land`,
  // so the head must be clear of every nearer plate there, which it is at DEER.
  const {F} = ctx.I;
  const head = (c, a) => {
    const D = F.deer;
    const hx = -15.5 + 2 * a, hy = 3.5 + 24 * a;
    c.poly([[-9, 18], [hx - 1.6 + 0.4 * a, hy + 1.2], [hx + 1.8, hy + 1.8 - 2.2 * a], [-5.5, 16]], D);
    c.ellipse(hx, hy, 2.2 + 1.4 * a, 3 - 0.8 * a, D);
    if (a > 0.6) {
      c.poly([[hx - 1.5, hy + 0.5], [hx - 3, hy + 4.5], [hx - 1, hy + 1.5]], D);
      c.poly([[hx + 1, hy + 1.5], [hx + 1.5, hy + 5.5], [hx + 2.5, hy + 1.5]], D);
    } else {
      c.poly([[hx + 0.5, hy + 2], [hx + 3, hy + 3.5], [hx + 1.5, hy + 1]], D);
    }
  };
  t.flipbook("deerGraze", "far", 44, 40, 1, (k, f) => head(canvas(f, 22, 34, 44, 40), 0), {fps: 1});
  const LIFT = [0, 0.35, 0.75, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0.75, 0.35, 0];
  t.flipbook("deerLift", "far", 44, 40, LIFT.length, (k, f) => head(canvas(f, 22, 34, 44, 40), LIFT[k]), {fps: 6, hold: true});
  const deerHead = {id: "deerHead", when: ["not-day", "not-dark"], anchor: {x: -DEER.x + 22, y: DEER.y + 34, fromRight: true},
    variants: {sprites: ["deerGraze", "deerLift"], stops: [{wind: 0, weights: [4, 1], none: 0}], slotSeconds: 60, salt: 77}};

  return {
    items: [
      owlDay.item("owlDay", OWL.x, OWL.y, {when: ["not-dark"]}),
      owlNight.item("owlNight", OWL.x, OWL.y, {when: ["dark", "not-lit"]}),
      owlWatching.item("owlWatching", OWL.x, OWL.y, {when: ["dark", "lit"]}),
    ],
    // The schedule's night begins before `dark` does: the book plays only over the night plate.
    props: [
      {id: "owlMoves", sprite: "owlMoves", schedule: "owl", when: ["dark", "not-lit"], anchor},
      {id: "squirrel", sprite: "squirrel", schedule: "squirrel", anchor: {x: SQ_W, y: SQ.top, fromRight: true}},
      deerHead,
    ],
  };
}
