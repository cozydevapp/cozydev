// The alarm's lanterns: a khom loi he readies, lights, holds and lets go.

// Where things are, from his middle as he stands at `launch` facing left: the basket before him at the palm's
// foot, his hands before him, and the ring on his cap between his raised hands.
const LX = -128;
const MX = LX, BX = MX - 17;
// A khom loi's paper, row by row from the bamboo ring (row 0) to the top, full (17 x 23) and slack (15 x 20): narrow
// at the ring and tapering out to it, widest from about half its height to four fifths of it, and rounded over the
// top, as a hot-air balloon of paper is. The ring is the same bamboo hoop in both, 9 wide.
const FULL_ROWS = [9, 9, 11, 11, 13, 13, 13, 15, 15, 15, 15, 17, 17, 17, 17, 17, 17, 17, 15, 15, 13, 11, 7];
const SLACK_ROWS = [9, 9, 11, 11, 11, 13, 13, 13, 13, 15, 15, 15, 15, 15, 15, 15, 13, 13, 11, 7];

function lanterns(ctx) {
  const {t} = ctx;
  // ---- the alarm's lanterns: a khom loi he readies, lights, holds and lets go ----
  // A khom loi: thin paper on a bamboo ring, open below, a wax cell on a wire across the opening. A bundle of them lies
  // folded flat on the basket at the palm's foot; he takes the top one, sets it on the bundle by its ring and opens it
  // upward with his hand on the ring, lights the cell in the opening, lifts it by the ring up beside him and over his
  // head while the hot air fills it, holds it until it pulls, and lets it go. The round is the alarm's script:
  // `launch` for a question, `launchDone` for done. Its light is the alarm's: drawn in `glow` while asking, `glowDone`
  // once done and `glowUrgent` when urgent; the unlit inks are the same in all three, and duller than any lit paper,
  // and so is the flame on the cell, which burns the same yellow-white whatever the paper's light.
  // `cream`, `rope` and `ropeShade` are the bundle's own inks (sky.js, the palette `things`), so that the folded
  // lantern he takes is drawn on the very pixels and in the very colours of the bundle's top.
  const glowInks = (paper, core, edge, warmC) => [
    ["paper", () => paper], ["core", () => core], ["edge", () => edge], ["warm", () => warmC],
    ["rim", () => [0.26, 0.14, 0.11]], ["unlit", pale([0.80, 0.74, 0.62], V(20), 0.02, 1.05)], ["unlitShade", pale([0.64, 0.58, 0.48], V(20), 0.02, 0.95)],
    ["cream", pale([0.98, 0.94, 0.82], V(4), 0.02, 0.94)], ["rope", pale([0.90, 0.82, 0.62], V(6), 0.02, 0.9)], ["ropeShade", pale([0.60, 0.50, 0.38], V(6), 0.02, 0.8)],
    ["flame", () => [1.0, 1.0, 1.0]],
  ];
  inkSet(t, sky, "glow", glowInks([0.99, 0.52, 0.22], [1.0, 0.95, 0.70], [0.82, 0.32, 0.16], [1.0, 0.76, 0.34]));
  inkSet(t, sky, "glowDone", glowInks([0.98, 0.90, 0.76], [1.0, 1.0, 0.96], [0.84, 0.76, 0.64], [1.0, 0.95, 0.84]));
  inkSet(t, sky, "glowUrgent", glowInks([0.94, 0.20, 0.15], [1.0, 0.62, 0.48], [0.66, 0.10, 0.10], [1.0, 0.38, 0.26]));
  const Gl = {paper: 1, core: 2, edge: 3, warm: 4, rim: 5, unlit: 6, unlitShade: 7, cream: 8, rope: 9, ropeShade: 10, flame: 11};
  const LIGHT = {done: "glowDone", urgent: "glowUrgent"};

  // Where it is, in the scene's coordinates (x from the right edge, negative; y up from the horizon, a pixel's row
  // the y of its lower edge). The basket's top is the bundle's top row (STOCK, routine.js): the ring stands on it,
  // a row over it, at the bundle's fifth column. He lifts it by its ring in his front hand, up beside him on the
  // basket's side (`HAND`: its ring at his hand as his arm comes up), and holds it up there by the ring on his raised
  // front hand, beside his cap's front and over its brim: its ring is never under his cap or his face, and its paper
  // rises clear over his cap, so that his head never covers it, and it does not move once his arms are up.
  const SX = -STOCK.x, RX = SX + 4, RY = STOCK.y;
  const HX = RX + 4, HY = RY + 12;
  const HAND = {x: RX + 2, y: RY + 3};
  const lerp = (a, b, f) => a + (b - a) * Math.max(0, Math.min(1, f));

  // The rows' widths for a lantern w by h, from the full or the slack drawing's.
  const rowsFor = (table, w, h) => {
    if (h === table.length && w === Math.max(...table)) return table;
    const most = Math.max(...table), out = [];
    for (let k = 0; k < h; k++) {
      const f = table[Math.min(table.length - 1, Math.floor((k + 0.5) / h * table.length))] / most;
      out.push(Math.max(1, 2 * Math.round((w * f - 1) / 2) + 1));
    }
    return out;
  };
  const fullRows = (h) => h === FULL_ROWS.length ? FULL_ROWS : rowsFor(FULL_ROWS, 17, h);
  // A lantern's inks, row k from its ring up: the paper lit up to the share litV of its height (strongest a little
  // over the flame, low in the middle, deeper at the top and along the sides), unlit over that; the ring's middle
  // three pixels its open mouth, with the burning cell's flame (2 x 2, in the mouth and the row over it, white, set
  // off from the brightest paper by a warm collar) when lit, or unlit. Painted as boxes, runs of one ink that repeat
  // row after row joined (a frame holds 64 shapes).
  const lantern = (c, cx, y0, rows, litV, flick, flame) => {
    const h = rows.length, W = Math.max(...rows), H = (W - 1) / 2;
    let open = {};
    const flush = (o) => c.box(cx + o.a, y0 + o.k0, cx + o.b, y0 + o.k1 + 1, o.q);
    for (let k = 0; k <= h; k++) {
      const next = {};
      if (k < h) {
        const w = rows[k], half = (w - 1) / 2, v = (k + 0.5) / h, ink = [];
        for (let i = -H; i <= H; i++) {
          const uRow = i / (half + 0.5), uW = i / (W / 2);
          let q = 0;
          const cell = h >= 3 && k <= 1 && (i === -1 || i === 0);
          if (Math.abs(i) > half) q = 0;
          else if (flame && cell) q = Gl.flame;
          else if (h >= 3 && k === 0) q = Math.abs(i) <= 1 ? (flame && litV > 0 ? Gl.warm : 0) : Gl.rim;
          else if (v < litV) {
            const d = Math.hypot(uW * 0.95, (v - 0.1) * 1.55);
            q = d < 0.40 + 0.07 * flick ? (k <= 2 ? Gl.warm : Gl.core) : d < 0.86 ? Gl.warm : (v > 0.86 || (w >= 9 && Math.abs(uRow) > 0.84)) ? Gl.edge : Gl.paper;
          } else q = (uRow > 0.45 || v > 0.9) ? Gl.unlitShade : Gl.unlit;
          ink.push(q);
        }
        let i = 0;
        while (i < ink.length) {
          let j = i;
          while (j < ink.length && ink[j] === ink[i]) j++;
          if (ink[i]) {
            const key = i + "," + j + "," + ink[i];
            next[key] = open[key] ? Object.assign(open[key], {k1: k}) : {a: i - H, b: j - H, q: ink[i], k0: k, k1: k};
            delete open[key];
          }
          i = j;
        }
      }
      for (const key in open) flush(open[key]);
      open = next;
    }
  };
  const FLICK = [0, 1, 0, 0, 1, 1, 0, 1, 0, 0, 0, 1];
  // The slack lantern just lit, as it stands on the basket when the light comes on: the glow up three quarters of it,
  // the top still unlit (asking, done and urgent must read apart in a still, where it stands lit on the basket).
  const LIT_V = 0.75;
  const justLit = (c, cx, y0) => lantern(c, cx, y0, SLACK_ROWS, LIT_V, 0, true);
  const fullLit = (c, cx, y0, flick) => lantern(c, cx, y0, FULL_ROWS, 1.02, flick, true);

  // The round: take, open, light, lift (the lit step), fill, held to 26 s, let go and look to 30 s; back is his way
  // out once the wait is over. The lit step begins with a tick (`LIGHT_UP`) in which the lantern on the basket lights
  // up where it stands; the lift lasts what its way needs at a pixel a tick (its two legs, 12 ticks); and the fill
  // gives the time back, so the end after the lighting (light-up, lift, fill, look) is 9.84 s as before.
  const ticks = (a, b) => Math.max(Math.abs(b.x - a.x), Math.abs(b.y - a.y));
  const LEGS = [ticks({x: RX, y: RY}, HAND), ticks(HAND, {x: HX, y: HY})];
  const LIFT_TICKS = LEGS[0] + LEGS[1], LIGHT_UP = 1 / 24;
  const P = {take: 1.2, open: 2.2, light: 1.6, lift: LIFT_TICKS / 24, look: 4, back: 2};
  P.fill = 5.84 - LIGHT_UP - P.lift;
  const T1 = P.take, T2 = T1 + P.open, T3 = T2 + P.light, T5 = T3 + LIGHT_UP + P.lift + P.fill;
  P.held = 26 - T5;

  // `prep`: the take, the opening and the lighting, at the basket. The lighting is a spark in the mouth and then the
  // cell's flame alone, on paper still unlit, so that what he readies before the light comes on (drawn in asking's
  // palette whatever the light will be) has no lit paper to change colour. Its last drawing, which it holds, is the
  // slack lantern just lit, in the light's own colour: in his round it is the light coming on (the lit step's first
  // tick, the glow up three quarters of the paper at once), and where the light is due before him it is what stands
  // on the basket, lit, and what he takes up, so a lantern lit before him never goes dark. Its first drawing is the
  // bundle's top as the basket shows it; played backward (an end before the lighting) the lantern folds and lies down
  // on the bundle again. His hand is on the ring all the while: `light`'s front hand two columns right of the ring and
  // two rows under it, `hold`'s on its right end.
  const PREP = {x0: RX - 8, top: RY + 23, w: 17, h: 25};
  const prepFrames = Math.round(T3 * 6);
  const prep = flip(t, "prep", "glow", PREP.w, PREP.h, -PREP.x0, PREP.top, prepFrames + 1, (k, c) => {
    const s = k / 6;
    if (k === 0) {           // the bundle's top, as it lies: two rows of folded paper and the rope's band over them
      c.box(SX, RY - 2, SX + 12, RY, Gl.cream);
      c.box(SX + 4, RY - 2, SX + 6, RY, Gl.rope);
    } else if (s < T1) {     // the top one slid out from under the band, lifted, and set on the bundle by its ring
      const f = k / Math.round(T1 * 6), cx = Math.round(lerp(SX + 5.5, RX, f)) - 5;
      const y = RY - 2 + Math.round(2 * f + 2 * Math.sin(Math.PI * f));
      c.box(cx, y + 1, cx + 11, y + 2, Gl.cream); c.box(cx, y, cx + 11, y + 1, Gl.rim);
    } else if (s < T2) {     // it opens upward on its ring, slack
      const f = (s - T1) / P.open;
      lantern(c, RX, RY, rowsFor(SLACK_ROWS, 15, Math.round(lerp(3, SLACK_ROWS.length, f))), 0, 0, false);
    } else if (k < prepFrames) {  // the match: a spark in the mouth, then the cell's flame burns
      const spark = s - T2 < 0.44;
      lantern(c, RX, RY, SLACK_ROWS, 0, 0, !spark);
      if (spark) c.box(RX - 1 + (k % 2) * 2, RY + (k % 3 === 0 ? 1 : 0), RX + (k % 2) * 2, RY + 1 + (k % 3 === 0 ? 1 : 0), Gl.flame);
    } else justLit(c, RX, RY);
  }, {fps: 6, hold: true});

  // `raise`: the lift and the fill, the lantern alone on its own track `lift`, its ring at the box's foot (row 22,
  // column 8). It begins on `prep`'s last drawing, the slack lantern just lit, at the same pixels, flickers as he
  // lifts it, and then swells from slack to full while the glow climbs to the top, ending on `full`'s first drawing.
  const RAISE = {w: 17, h: 23};
  const anchorAt = (x, y, h) => ({x: -(x - 8), y: y + h, fromRight: true});
  const lift = [["liftBasket", RX, RY], ["liftHand", HAND.x, HAND.y], ["liftHeld", HX, HY]];
  for (const [name, x, y] of lift) t.place(name, anchorAt(x, y, RAISE.h));
  // A key at the lift's end and again a second before the loop's, so that it holds there for longer than `raise` is
  // ever shown, and the way back to the first key keeps to a pixel a tick.
  t.track("lift", 12, [
    {t: 0, place: "liftBasket"},
    {t: LEGS[0] / 24, place: "liftHand"},
    {t: P.lift, place: "liftHeld"},
    {t: 11, place: "liftHeld"},
  ]);
  const raiseFrames = Math.floor((P.lift + P.fill) * 6);
  flip(t, "raise", "glow", RAISE.w, RAISE.h, 8, RAISE.h, raiseFrames + 1, (k, c) => {
    const s = k / 6;
    if (s < P.lift) { lantern(c, 0, 0, SLACK_ROWS, LIT_V, FLICK[k % FLICK.length], true); return; }
    const f = (s - P.lift) / (P.fill - 0.5);
    if (f >= 1) { fullLit(c, 0, 0, 0); return; }
    // The hot air fills it, in eight steps (a flipbook holds 64 drawings): the glow climbs and the paper swells.
    const g = Math.floor(f * 8) / 8, w = g < 0.5 ? 15 : 17, h = Math.round(lerp(SLACK_ROWS.length, FULL_ROWS.length, g));
    lantern(c, 0, 0, w === 15 ? rowsFor(SLACK_ROWS, 15, h) : fullRows(h), lerp(LIT_V, 1.02, g), FLICK[k % FLICK.length], true);
  }, {fps: 6, hold: true});

  // `full`: the full lantern pulling at his hands, its flame flickering, in `raise`'s box (its ring the box's foot,
  // row 22). It bobs a row on its own track `bob`, up for half a second in each 10/6, so that the light on it rides
  // the bob with it.
  flip(t, "full", "glow", RAISE.w, RAISE.h, 8, RAISE.h, FLICK.length, (k, c) => fullLit(c, 0, 0, FLICK[k]), {fps: 6});
  t.place("heldBob", anchorAt(HX, HY + 1, RAISE.h));
  t.track("bob", 10 / 6, [
    {t: 0, place: "liftHeld"},
    {t: 7 / 6, place: "liftHeld"},
    {t: 7 / 6 + 1 / 24, place: "heldBob"},
    {t: 10 / 6 - 1 / 24, place: "heldBob"},
  ]);
  // `risen`: the climb, shrinking as it goes away, from its ring's middle (the box's foot, row 22, column 8), so the
  // light on it stays on the dot; each let-go takes the next of three drifts. It leaves his hands at once: 12 rows up
  // in its first two seconds, then about 6 a second.
  const WAY = [[0, 0, 0], [2, 0, 12], [4, 1, 26], [8, 3, 52], [16, 8, 100], [28, 14, 166], [44, 12, 250], [66, -12, 318]];
  const CLIMB = 66, DRIFT = [0, -0.8, 0.7];
  const sizeAt = (s) => s < 8 ? 1 : s < CLIMB - 6 ? 1 - 0.72 * smooth(8, CLIMB - 6, s) : 0.28 - 0.2 * (s - (CLIMB - 6)) / 6;
  flip(t, "risen", "glow", 17, 23, 8, 23, CLIMB * 6 + 1, (k, c) => {
    const s = k / 6;
    if (s >= CLIMB) return;
    const z = sizeAt(s), w = Math.max(1, 2 * Math.round((FULL_ROWS[11] * z - 1) / 2) + 1), h = Math.max(1, Math.round(FULL_ROWS.length * z));
    // The last of it a dot of 1 x 2 and then of 1 x 1, its light gone with it (`end` 0 in night.js).
    if (h < 3) c.box(0, 0, 1, s >= CLIMB - 0.5 ? 1 : h, k % 2 ? Gl.warm : Gl.paper);
    else if (z === 1) fullLit(c, 0, 0, FLICK[k % FLICK.length]);
    else lantern(c, 0, 0, fullRows(h).map((r) => Math.max(1, 2 * Math.round((r * w / 17 - 1) / 2) + 1)), 1.02, FLICK[k % FLICK.length], true);
  }, {fps: 6, hold: true});
  const tracks = DRIFT.map((drift, i) => {
    const keys = WAY.map(([s, dx, dy], q) => {
      const name = "up" + i + "_" + q;
      t.place(name, anchorAt(HX + dx + Math.round(drift * 20 * dy / 318), HY + dy, 23));
      return {t: s, place: name};
    });
    t.track("up" + i, 600, keys);
    return "up" + i;
  });
  const lanternItems = [
    prep.item("prep", 0, 0, {hidden: true, alarmLight: LIGHT}),
    {id: "raise", sprite: "raise", track: "lift", hidden: true, alarmLight: LIGHT},
    {id: "full", sprite: "full", track: "bob", hidden: true, alarmLight: LIGHT},
    {id: "risen", sprite: "risen", tracks, hidden: true, runsItsCourse: true, alarmLight: LIGHT},
  ];
  // The lift's arms: his front hand goes up with the ring, from `hold`'s on the ring at the basket through `conjure`'s
  // three (both arms out at his chest, then raised out and up) to `lantern`'s, both hands up beside his cap, as the
  // ring comes past it (`ARMS`: the pose, how many ticks it stands while the ring rises a pixel a tick, and the frame
  // it holds), and the ring comes to rest on his raised front hand a tick after.
  const ARMS = [["hold", 4, 0], ["conjure", 2, 0], ["conjure", 3, 1], ["conjure", 2, 2]];
  const arms = ARMS.reduce((n, a) => n + a[1], 0);
  const at = {place: "launch", facingRight: false};
  const round = [
    Object.assign({seconds: P.take, pose: "light", show: ["prep"]}, at),
    Object.assign({seconds: P.open, pose: "hold"}, at),
    Object.assign({seconds: P.light, pose: "light"}, at),
    Object.assign({seconds: LIGHT_UP, pose: "light", alarm: "lit"}, at),
    ...ARMS.map(([pose, n, frame], i) => Object.assign({seconds: n / 24, pose, frame},
      i === 0 ? {hide: ["prep"], show: ["raise"]} : {}, at)),
    Object.assign({seconds: P.lift - arms / 24, pose: "lantern"}, at),
    Object.assign({seconds: P.fill, pose: "lantern"}, at),
    Object.assign({seconds: P.held, pose: "lantern", alarm: "held", hide: ["prep", "raise"], show: ["full"]}, at),
    Object.assign({seconds: P.look, pose: "look", hide: ["prep", "raise", "full"], show: ["risen"]}, at),
    Object.assign({seconds: P.back, pose: "light", alarm: "back"}, at),
  ];
  t.script("launch", round);
  t.script("launchDone", round.map((s) => Object.assign({}, s)));
  return lanternItems;
}
