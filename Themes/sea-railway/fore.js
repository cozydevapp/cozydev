// What stands nearest in the shallows: stones, sea grass, the old piles, his rowing boat, and the gull on its pile.

// A blade of grass or a reed as plumb runs of whole pixels: from (x, y) up `h`, its tip `lean` to the side.
function blade(c, x, y, h, lean, i, w) {
  let a = 0, xa = 0;
  for (let j = 1; j <= h; j++) {
    const xo = j < h ? Math.round(lean * (j / h) * (j / h)) : null;
    if (xo !== xa) {
      c.box(x + xa, y + a, x + xa + (w && a < h * 0.5 ? w : 1), y + j, i);
      a = j;
      xa = xo;
    }
  }
}

function drawFore(ctx) {
  const {t, P} = ctx, F = P.fore;
  const pg = pager(t, "fore", "fore", -262, 0, -296, -92), r = rng(77);
  const mirrorOf = (x, y, rx, n, i) => {
    for (let d = 1; d <= n; d++) {
      const w = rx * (1 - 0.22 * d) * (0.8 + 0.3 * r()), o = (r() - 0.5) * 3;
      if (w > 1.5) pg.box(Math.round(x - w + o), y - 2 * d, Math.round(x + w + o), y - 2 * d + 1, i);
    }
  };
  // Stones breaking the surface, the largest lowest, each with its mirror under it.
  for (const [x, y, rx, ry] of STONES) {
    mirrorOf(x, y, rx, Math.max(2, Math.round(ry / 2.2)), F.mStone);
    stone(pg, x, y, rx, ry, F, ry > 5 ? 0.3 : 0);
  }
  // Sea grass standing in the water by them.
  for (const [x0, y, n, tall] of GRASS) {
    for (let q = 0; q < n; q++) {
      const x = Math.round(x0 + (q - n / 2) * 3 + 2 * r()), h = Math.round(tall * (0.55 + 0.5 * r())), lean = (q % 2 ? 1 : -1) * (1 + 3 * r()) * (tall / 16);
      pg.box(x - 1, y - 2 - Math.round(3 * r()), x + 2, y - 1, F.mReed);
      blade(pg, x, y, h, lean, q % 3 ? F.reed : F.reedLit, tall > 15 ? 2 : 1);
      if (tall > 15 && q % 3 === 0) pg.box(x + Math.round(lean) - 1, y + h - 5, x + Math.round(lean) + 1, y + h - 1, F.reedHead);
    }
  }
  // Two old piles of a jetty that is gone.
  for (const [x, y, h] of PILES) {
    for (let d = 1; d <= 6; d++) if (d < 3 || r() < 0.75) pg.box(x - Math.round(r()), y - 2 * d, x + 5 + Math.round(r()), y - 2 * d + 1, F.pileDark);
    pg.box(x + 1, y - 1, x + 6, y + h - 1, F.key);
    pg.box(x, y, x + 5, y + h, F.pile);
    pg.box(x, y, x + 1, y + h, F.pileLit);
    pg.box(x + 3, y, x + 5, y + h, F.pileDark);
    pg.box(x, y + h - 1, x + 4, y + h, F.pileLit);
    pg.box(x, y, x + 5, y + 2, F.moss);
    pg.box(x + 2, y + Math.round(h * 0.4), x + 3, y + Math.round(h * 0.75), F.pileDark);
  }
  // His rowing boat, made fast to a short pile at the deck's right end: it lies across the view.
  {
    const x0 = BOAT.x0, x1 = BOAT.x1, y = BOAT.y;
    for (let d = 1; d <= 5; d++) {
      let x = x0 + 2 + d + 3 * r();
      while (x < x1 - 2 - d) {
        const L = 5 + 9 * r();
        pg.box(Math.round(x), y - 2 * d, Math.round(Math.min(x1 - 2 - d, x + L)), y - 2 * d + 1, d < 2 ? F.pileDark : F.mHull);
        x += L + 2 + d * 2 * r();
      }
    }
    const hull = [[x0 + 3, y], [x1 - 6, y], [x1 - 1, y + 5], [x1 + 1, y + 9], [x0 - 1, y + 7], [x0, y + 3]];
    pg.poly(shift(hull, 1, -1), F.key);
    pg.poly(hull, F.hull);
    pg.poly(clipPolygon(hull, 1, y + 3, -1), F.hullShade);
    pg.poly([[x0 - 1, y + 7], [x1 + 1, y + 9], [x1 + 1, y + 8], [x0 - 1, y + 6]], F.gunwale);
    pg.box(x0 + 2, y + 2, x1 - 5, y + 3, F.hull);
    // The thwarts' ends and the oars laid along her, their blades out over the stern.
    for (const x of [x0 + 12, x0 + 24, x0 + 35]) pg.box(x, y + 7, x + 3, y + 9, F.inside);
    pg.box(x0 - 9, y + 9, x0 + 26, y + 10, F.inside);
    pg.box(x0 - 12, y + 8, x0 - 6, y + 11, F.insideDark);
    pg.box(x0 - 12, y + 10, x0 - 6, y + 11, F.inside);
    // The pile and the line to it.
    const px = x1 + 8;
    for (let d = 1; d <= 4; d++) if (d < 3 || r() < 0.7) pg.box(px, y - 2 - 2 * d, px + 4, y - 1 - 2 * d, F.pileDark);
    pg.box(px + 1, y - 3, px + 5, y + 12, F.key);
    pg.box(px, y - 2, px + 4, y + 13, F.pile);
    pg.box(px, y - 2, px + 1, y + 13, F.pileLit);
    pg.box(px + 3, y - 2, px + 4, y + 13, F.pileDark);
    pg.box(px, y + 8, px + 4, y + 9, F.rope);
    runs(pg, x1 + 1, px, (x) => y + 8.4 - 1.8 * Math.sin(Math.PI * (x - x1 - 1) / (px - x1 - 1)), 1, F.rope);
  }
  return pg.items;
}
// The stones breaking the surface [x, y, rx, ry], the largest lowest, and the sea grass by them [x, y, blades, tall].
const STONES = [[-196, -116, 7, 4], [-181, -120, 11, 6], [-34, -140, 9, 5], [-104, -160, 17, 9], [-128, -165, 8, 4.5], [-58, -214, 27, 14], [-22, -222, 12, 7],
  [-206, -246, 22, 12], [-128, -270, 16, 9], [-12, -282, 22, 12]];
const GRASS = [[-170, -121, 5, 13], [-204, -118, 3, 9], [-44, -142, 4, 11], [-84, -162, 6, 17], [-120, -168, 4, 12], [-88, -218, 7, 22], [-30, -226, 5, 16],
  [-232, -250, 6, 20], [-178, -252, 5, 18], [-110, -274, 6, 20], [-36, -286, 6, 22]];
const PILES = [[-218, -148, 20], [-166, -170, 27]];
const BOAT = {x0: -58, x1: -14, y: -112};

// ---- the gull on the far pile: it stands, looks the other way, and bends to its feathers ----
// One drawing of it standing on its feet at (0, 0), facing left, drawing k of its 62: k 6 to 17 its head turned,
// 40 to 45 bent to its feathers.
// ---- the water in the shallows, lapping [the owner at the stop: "Vattnet nedanför, där måsen sitter och båten ligger
// kanske också ska vara lite mer levande, alltså som de andra vattnet?"] ----
// The water under the deck is the sky's gradient with still mirrors on it; the engine's sea moves only in its strip
// at the horizon. Over the shallows lie ripples that sway a little to and fro and lengthen and shorten as they go,
// a dark side and a lit side, on rows that crowd toward the deck as the sea's do, in a book of LAP.frames drawings
// at LAP.fps that loops. It is in `life`, in front of the shallows' things, so no ripple is drawn over a stone, its
// grass, a pile, the boat or their mirrors.
const LAP = {x0: -250, x1: -2, y0: -292, y1: -90, frames: 34, fps: 6};
function lapping(ctx) {
  const {t, P} = ctx, W = P.water, r = rng(515);
  // What stands in the water, as boxes [x0, y0, x1, y1] with a margin: the stones and their mirrors, the grass, the
  // piles and their mirrors, the boat and its mirror.
  const clear = [];
  for (const [x, y, rx, ry] of STONES) clear.push([x - rx - 3, y - 2 * Math.round(ry / 2.2) - 3, x + rx + 3, y + ry + 3]);
  for (const [x0, y, n, tall] of GRASS) clear.push([x0 - n * 1.5 - 4, y - 6, x0 + n * 1.5 + 6, y + tall + 2]);
  for (const [x, y, h] of PILES) clear.push([x - 3, y - 15, x + 9, y + h + 2]);
  clear.push([BOAT.x0 - 4, BOAT.y - 14, BOAT.x1 + 4, BOAT.y + 14]);
  const free = (xa, xb, y) => !clear.some(([a, b, c, d]) => xb >= a && xa <= c && y >= b && y <= d);
  // The ripples: a row every few points, closer toward the deck; each a dash with its own phase and length.
  const ripples = [];
  for (let y = LAP.y0 + 4; y <= LAP.y1 - 4; ) {
    const near = (y - LAP.y0) / (LAP.y1 - LAP.y0);
    let x = LAP.x0 + 10 * r() + 40 * (1 - near);
    while (x < LAP.x1 - 6) {
      const L = 4 + 9 * (1 - near) * r() + 3 * r();
      if (r() < 0.32 && free(x - 3, x + L + 3, y)) ripples.push({x, y, L, phase: r(), low: y < -190});
      x += L + 14 + 26 * r();
    }
    y += near > 0.6 ? 7 : near > 0.3 ? 9 : 11;
  }
  if (ripples.length > 31) ripples.length = 31;
  const book = flip(t, "lap", "water", LAP.x1 - LAP.x0, LAP.y1 - LAP.y0, -LAP.x0, LAP.y1, LAP.frames, (k, c) => {
    for (const q of ripples) {
      const a = 2 * Math.PI * (k / LAP.frames + q.phase);
      const dx = Math.round(1.6 * Math.sin(a)), grow = Math.round(q.L * (0.72 + 0.28 * Math.cos(a)));
      const xa = Math.round(q.x) + dx, xb = xa + Math.max(2, grow);
      c.box(xa, q.y, xb, q.y + 1, q.low ? W.rippleLow : W.ripple);
      c.box(xa + 1, q.y + 1, xb - 1, q.y + 2, q.low ? W.glintLow : W.glint);
    }
  }, {fps: LAP.fps});
  return book.item("lap", 0, 0);
}

function gullStanding(c, F, k) {
  const turned = k >= 6 && k < 18, preen = k >= 40 && k < 46;
  c.box(-1, 0, 0, 2, F.beak);
  c.box(1, 0, 2, 2, F.beak);
  c.ellipse(0, 4.5, 4.5, 2.8, F.gull);
  c.box(-1, 3, 5, 6, F.gullGrey);
  c.box(3, 4, 7, 5, F.gullDark);
  c.box(-4, 3, -2, 4, F.gull);
  if (preen) {
    c.box(-4, 4, -1, 7, F.gull);
    c.box(-3, 3, -1, 4, F.beak);
  } else {
    c.box(-4, 6, -1, 10, F.gull);
    c.box(-4, 7, -2, 10, F.gull);
    if (turned) { c.box(-1, 8, 1, 9, F.beak); c.box(-3, 8, -2, 9, F.gullDark); }
    else { c.box(-6, 8, -4, 9, F.beak); c.box(-3, 8, -2, 9, F.gullDark); }
  }
}
function gull(ctx) {
  const {t, P} = ctx, F = P.fore, W = 16, H = 12, FRAMES = 62;
  const book = flip(t, "gull", "fore", W, H, 8, H, FRAMES, (k, c) => gullStanding(c, F, k), {fps: 6});
  // Asked mid-reel, the gull flies home on the reel's clock without him (playsOut), so it is back on its pile only as
  // the reel would have ended, not on the alarm's tick.
  return Object.assign(book.item("gull", GULL.x, GULL.y), {playsOut: true});
}
// Where the gull's feet stand on its pile.
const GULL = {x: PILES[1][0] + 3, y: PILES[1][1] + PILES[1][2]};

// The gull's flight to the deck beside him and back, for the catch's end with catch.end = "gull" (fishing.js): a
// flipbook on a track, both from the start of the step that shows it, while the gull on its pile is hidden. It
// stands as the gull on the pile stands (the same drawing on the same pixels), takes off at 0.5 s, flies up over
// the halt in a curve and comes down on the deck at `deck` by 6.0 s, facing him; it eats the fish he throws it from
// 7.25 s (lying where `fishAt` says, drawn here in the fish's own inks, which are the fore's), takes off at 9.0 s,
// flies the same curve back to its pile by 14.5 s, and turns to face left as it did by 15.0 s. 24 drawings at
// most; it moves at most 22 pt a second, under the 24 a track may.
function gullFlight(ctx, deck, fishAt) {
  const {t, P} = ctx, F = P.fore, FPS = 12, LOOP = 20;
  const W = 40, H = 26, OX = 24, OY = 18;
  const pile = [GULL.x, GULL.y];
  const bez = (a, b, c, u) => [0, 1].map((i) => (1 - u) * (1 - u) * a[i] + 2 * (1 - u) * u * b[i] + u * u * c[i]);
  const ctrl = [deck[0] + 14, deck[1] + 34];
  const pts = [0, 0.2, 0.4, 0.6, 0.8, 1].map((u) => bez(pile, ctrl, deck, u)).map(([x, y]) => [Math.round(x), Math.round(y)]);
  const lens = pts.slice(1).map((p, i) => Math.hypot(p[0] - pts[i][0], p[1] - pts[i][1]));
  const total = lens.reduce((a, b) => a + b, 0);
  const OUT = [0.5, 6.0], BACK = [9.0, 14.5];
  if (total / (OUT[1] - OUT[0]) > 22) throw new Error("the gull's flight is " + total + " pt in " + (OUT[1] - OUT[0]) + " s");
  pts.forEach(([x, y], i) => t.place("gull" + i, {x: OX - x, y: y + OY, fromRight: true}));
  // Its feet on the pile and on the deck, as points, for the moments' `meets`.
  t.place("gullPile", {x: -pile[0], y: pile[1], fromRight: true});
  t.place("gullDeck", {x: -deck[0], y: deck[1], fromRight: true});
  const along = (span, order) => {
    const keys = [];
    let at = 0;
    order.forEach((i, n) => {
      if (n > 0) at += lens[Math.min(i, order[n - 1])] / total;
      keys.push({t: span[0] + at * (span[1] - span[0]), place: "gull" + i});
    });
    return keys;
  };
  const last = pts.length - 1, idx = pts.map((p, i) => i);
  t.track("gullFlight", LOOP, [{t: 0, place: "gull0"}, ...along(OUT, idx), ...along(BACK, idx.slice().reverse())]);

  // Its drawings, facing left (s = 1) or right (s = -1): standing; on the wing with its wings up, level or down; and
  // at the fish: bent to it, with it in its beak, and swallowing it, its head up.
  const flying = (c, s, wing, legs) => {
    const X = (x) => s * x;
    const bx = (x0, y0, x1, y1, i) => c.box(Math.min(X(x0), X(x1)), y0, Math.max(X(x0), X(x1)), y1, i);
    const pl = (pts, i) => c.poly(pts.map(([x, y]) => [X(x), y]), i);
    if (legs) { bx(-1, 2, 0, 4, F.beak); bx(1, 2, 2, 4, F.beak); }
    pl([[4, 5], [9, 6.5], [9, 4.5], [4, 4]], F.gullGrey);
    c.ellipse(X(0.5), 5.5, 5, 2.4, F.gull);
    c.ellipse(X(-4.5), 7.5, 2.2, 2, F.gull);
    bx(-9, 7, -6, 8, F.beak);
    bx(-5, 8, -4, 9, F.gullDark);
    if (wing === "up") { pl([[-2, 7], [3, 7], [6, 17], [3, 18]], F.gullGrey); bx(3, 15, 6, 18, F.gullDark); }
    else if (wing === "level") { pl([[-2, 7.5], [3, 7.5], [10, 10], [8, 11]], F.gullGrey); bx(8, 9, 11, 11, F.gullDark); }
    else { pl([[-2, 6.5], [3, 6.5], [4, -2], [2, -3]], F.gullGrey); bx(2, -3, 4, -1, F.gullDark); }
  };
  const inFish = {fish: F.stoneLit, fishBack: F.stoneShade, fishKey: F.gullDark};
  // The fish in the scene's own coordinates, drawn into a frame whose feet stand on the deck.
  const deckPen = (c) => ({
    poly: (p, i) => c.poly(p.map(([x, y]) => [x - deck[0], y - deck[1]]), i),
    box: (x0, y0, x1, y1, i) => c.box(x0 - deck[0], y0 - deck[1], x1 - deck[0], y1 - deck[1], i),
  });
  // Bent to the deck, where the fish lies.
  const bent = (c) => {
    c.box(-1, 0, 0, 2, F.beak); c.box(1, 0, 2, 2, F.beak);
    c.ellipse(0.5, 4.5, 4.5, 2.8, F.gull);
    c.box(-1, 3, 5, 6, F.gullGrey); c.box(3, 4, 7, 5, F.gullDark);
    c.box(-6, 2, -2, 5, F.gull); c.box(-8, 2, -6, 3, F.beak); c.box(-5, 4, -4, 5, F.gullDark);
  };
  const book = flip(t, "gullFly", "fore", W, H, OX, OY, LOOP * FPS, (k, c) => {
    const q = k / FPS;
    const atDeck = q >= OUT[1] && q < BACK[0];
    if (q < OUT[0]) return gullStanding(c, F, 0);
    if (q < OUT[1]) {
      const into = q - OUT[0], left = OUT[1] - q;
      if (into < 0.25 || left < 0.25) return flying(c, 1, "up", true);
      return flying(c, 1, ["up", "level", "down", "level"][Math.floor(into * 8) % 4], false);
    }
    if (atDeck) {
      const e = q - 7.25;
      // The fish itself is gullFish's and gullFishUnder's, below: here the gull stands, bends to the deck and stands.
      if (e >= 0.35 && e < 0.75) return bent(c);
      if (e >= 1.25 && e < 1.65) {
        // Swallowing it, its head up and the tail in its beak.
        c.box(-1, 0, 0, 2, F.beak); c.box(1, 0, 2, 2, F.beak);
        c.ellipse(0, 4.5, 4.5, 2.8, F.gull);
        c.box(-1, 3, 5, 6, F.gullGrey); c.box(3, 4, 7, 5, F.gullDark);
        c.box(-4, 4, -1, 11, F.gull); c.box(-3, 11, -2, 13, F.beak); c.box(-3, 9, -2, 10, F.gullDark);
        return;
      }
      return gullStanding(c, F, 0);
    }
    if (q < BACK[1]) {
      const into = q - BACK[0], left = BACK[1] - q;
      if (into < 0.25 || left < 0.25) return flying(c, -1, "up", true);
      return flying(c, -1, ["up", "level", "down", "level"][Math.floor(into * 8) % 4], false);
    }
    if (q < 15.0) {
      // Landed facing right; then it turns to face left as on its pile.
      return gullStanding({box: (x0, y0, x1, y1, i) => c.box(-x1, y0, -x0, y1, i), ellipse: (x, y, rx, ry, i) => c.ellipse(-x, y, rx, ry, i)}, F, 0);
    }
    return gullStanding(c, F, 0);
  }, {fps: FPS, hold: true});
  // The fish he threw it, on the same track and clock: in front of the gull, lying over its feet from 7.25 s, as the
  // thrown fish lay over them a tick before (fishing.js draws after it), and in its beak from 8.0 s; behind it, under
  // its bent head, from 7.6 s (gullFishUnder, drawn before gullFly); gone into it at 8.5 s. Neither is marked to play
  // out, so an alarm before the throw takes the fish with what he held, and the gull bends to an empty deck.
  const fishBook = (name, draw) => flip(t, name, "fore", W, H, OX, OY, LOOP * FPS, (k, c) => draw(k / FPS - 7.25, c), {fps: FPS, hold: true});
  fishBook("gullFish", (e, c) => {
    if (e >= 0 && e < 0.35) drawFish(deckPen(c), fishAt.mouth, fishAt.angle, inFish);
    if (e >= 0.75 && e < 1.25) drawFish(deckPen(c), [deck[0] - 7, deck[1] + 8], 0.3, inFish, undefined, 8);
  });
  fishBook("gullFishUnder", (e, c) => {
    if (e >= 0.35 && e < 0.75) drawFish(deckPen(c), fishAt.mouth, fishAt.angle, inFish);
  });
  return [
    {id: "gullFishUnder", sprite: "gullFishUnder", track: "gullFlight", hidden: true},
    {id: "gullFly", sprite: "gullFly", track: "gullFlight", hidden: true, playsOut: true},
    {id: "gullFish", sprite: "gullFish", track: "gullFlight", hidden: true},
  ];
}
