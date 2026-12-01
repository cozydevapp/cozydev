// The halt: the boardwalk, the deck on its piles, the shelter, the name board, the lamp on its
// post, and the track.

// ---- the halt: the boardwalk, the deck on its piles, the shelter, the name board ----
function drawHalt(ctx) {
  const {area, P} = ctx, K = P.halt, S = P.shed, items = [];
  {
    // The boardwalk runs from the islet's shore down the picture to the deck: its top is what one sees, boards as
    // level rows, one width all the way, a pair of piles in the open water.
    const {x0, x1, top} = WALKWAY, a = area("walkway", "halt", x0 - 3, PL.back - 1, x1 + 3, top + 1), c = a.c;
    for (let y = PL.back; y < top; y += 2) c.box(x0, y, x1, y + 2, ((y - PL.back) / 2) % 2 ? K.board0 : K.board1);
    c.box(x0, PL.back, x0 + 1, top, K.boardSide);
    c.box(x1 - 1, PL.back, x1, top, K.boardSide);
    c.box(x0, top - 1, x1, top, K.k0);
    for (const y of [-31, -42]) {
      c.box(x0 - 2, y - 2, x0, y + 3, K.pile);
      c.box(x0 - 2, y + 2, x0, y + 3, K.pileLit);
      c.box(x1, y - 2, x1 + 2, y + 3, K.pileDark);
    }
    items.push(a.item());
  }
  {
    const a = area("deck", "halt", PL.x0 - 2, PL.foot - 6, PL.x1 + 3, PL.back + 1), c = a.c;
    // The piles down into the water, under the deck.
    for (let x = PL.x0 + 8; x < PL.x1 - 4; x += 21) {
      c.box(x, PL.foot - 5, x + 3, PL.foot + 1, K.pile);
      c.box(x, PL.foot - 5, x + 1, PL.foot + 1, K.pileLit);
      c.box(x + 2, PL.foot - 5, x + 3, PL.foot + 1, K.pileDark);
      c.box(x, PL.foot - 5, x + 3, PL.foot - 3, K.weed);
    }
    // The face under the edge, in shade.
    c.box(PL.x0 + 1, PL.foot, PL.x1, PL.lip - 2, K.face);
    c.box(PL.x1, PL.foot, PL.x1 + 1, PL.lip - 2, K.key);
    // The planks, toned along the deck; they lie across it, so their joints run up the picture.
    const toneAt = (x) => Math.round(5 * smooth(PL.x0 + 30, PL.x1, x));
    toned(c, [[PL.x0, PL.lip], [PL.x1, PL.lip], [PL.x1, PL.back], [PL.x0, PL.back]], 0, PL.x0, PL.x1, toneAt, (q) => K["k" + q]);
    for (let x = PL.x0 + 5; x < PL.x1 - 1; x += 7) c.box(x, PL.lip, x + 1, PL.back, K.joint);
    c.box(PL.x0, PL.back - 1, PL.x1, PL.back, K.joint);
    // The edge board with its white line, and its key.
    c.box(PL.x0 - 1, PL.lip - 2, PL.x1 + 1, PL.lip, K.lip);
    c.box(PL.x0 - 1, PL.lip - 1, PL.x1 + 1, PL.lip + 1, K.edge);
    c.box(PL.x0, PL.lip - 3, PL.x1 + 2, PL.lip - 2, K.key);
    items.push(a.item());
  }
  {
    // The shelter: three walls of sea-green boards under a lean-to roof of tin, open toward the track; a seat, a
    // timetable and a life buoy on its back wall.
    const {x0, x1} = SHELTER, B = PL.back - 2, a = area("shelter", "shed", x0 - 5, SEAT.feet - 1, x1 + 6, B + 29), c = a.c;
    c.box(x1, B - 1, x1 + 1, B + 20, S.key);
    c.box(x0 + 3, B, x1 - 3, B + 21, S.inner);
    for (let x = x0 + 7; x < x1 - 4; x += 5) c.box(x, B, x + 1, B + 21, S.innerLit);
    c.box(x0 + 3, B + 19, x1 - 3, B + 21, S.key);
    c.box(x0, B, x0 + 3, B + 23, S.s0);
    c.box(x0 + 2, B, x0 + 3, B + 23, S.s2);
    c.box(x1 - 3, B, x1, B + 21, S.s2);
    c.box(x1 - 1, B, x1, B + 21, S.s3);
    // The seat along the back wall, low enough for him to sit on it under the roof: its top 3 over his feet (SEAT),
    // its legs on the deck a row nearer than the walls' foot.
    const sf = SEAT.feet;
    c.box(SEAT.x0 + 1, sf, SEAT.x0 + 3, sf + 2, S.seatDark);
    c.box(SEAT.x1 - 3, sf, SEAT.x1 - 1, sf + 2, S.seatDark);
    c.box(SEAT.x0, sf + 1, SEAT.x1, sf + 3, S.seat);
    c.box(SEAT.x0, sf + 1, SEAT.x1, sf + 2, S.seatDark);
    // The timetable, and the buoy on its hook.
    c.box(x0 + 7, B + 9, x0 + 15, B + 18, S.white);
    for (const y of [11, 13, 15]) c.box(x0 + 8, B + y, x0 + 14, B + y + 1, S.letter);
    c.ellipse(x1 - 11.5, B + 12.5, 5, 5, S.buoyDark);
    c.ellipse(x1 - 12, B + 13, 5, 5, S.buoy);
    c.box(x1 - 13, B + 16, x1 - 11, B + 18, S.white);
    c.box(x1 - 13, B + 8, x1 - 11, B + 10, S.white);
    c.ellipse(x1 - 12, B + 13, 2.2, 2.2, S.inner);
    // The roof: a slab of tin sloping a little to the right, overhanging all round.
    const slab = [[x0 - 4, B + 23], [x1 + 4, B + 21], [x1 + 4, B + 25], [x0 - 4, B + 27]];
    c.poly(shift(slab, 1, -1), S.key);
    c.poly(slab, S.tin);
    c.poly([[x0 - 4, B + 26], [x1 + 4, B + 24], [x1 + 4, B + 25], [x0 - 4, B + 27]], S.tinLit);
    c.poly([[x0 - 4, B + 23], [x1 + 4, B + 21], [x1 + 4, B + 22], [x0 - 4, B + 24]], S.tinShade);
    items.push(a.item());
  }
  {
    // The name board on its two posts. (The sketch's two churns by the shelter are the goods' first two, goods.js.)
    const B = PL.back - 2, a = area("board", "shed", -180, B - 1, -151, B + 22), c = a.c;
    for (const x of [-176, -157]) {
      c.box(x + 1, B - 1, x + 3, B + 12, S.key);
      c.box(x, B, x + 2, B + 13, S.postWood);
    }
    c.box(-178, B + 10, -152, B + 20, S.key);
    c.box(-179, B + 11, -153, B + 21, S.letter);
    c.box(-178, B + 12, -154, B + 20, S.white);
    c.box(-178, B + 12, -154, B + 13, S.whiteShade);
    for (const [x, w] of [[2, 2], [5, 3], [9, 2], [12, 3], [16, 2], [19, 3]]) c.box(-178 + x, B + 15, -178 + x + w, B + 18, S.letter);
    items.push(a.item());
  }
  return items;
}

// ---- the windsock at the deck's right end [the owner at the stop: "Jaha, jag trodde det var en vindstrut. Jag tror
// faktiskt en vindstrut hade varit lite roligare att kolla på."]: a mast on a foot with a swivel at its head (a
// plate), and the sock, red and white, blowing out to the right from the swivel (a book in `life`) ----
function drawWindsock(ctx) {
  const {area, P} = ctx, I = P.iron, {x, foot, top} = WINDSOCK;
  const a = area("sockMast", "iron", x - 3, foot - 2, x + 6, top + 4), c = a.c;
  c.box(x + 1, foot - 1, x + 4, top - 1, I.key);
  // The foot, lit to the left.
  c.box(x - 1, foot, x + 4, foot + 2, I.iron);
  c.box(x - 1, foot + 1, x + 1, foot + 2, I.ironLit);
  // The mast: a lattice of iron, its left column lit, its right in shade, a bar across it every few rows.
  c.box(x, foot + 2, x + 3, top, I.ironMid);
  c.box(x, foot + 2, x + 1, top, I.ironLit);
  c.box(x + 2, foot + 2, x + 3, top, I.iron);
  for (let y = foot + 5; y < top - 4; y += 4) c.box(x, y, x + 3, y + 1, I.iron);
  // The swivel at its head, and a knob over it.
  c.box(x - 1, top - 3, x + 4, top, I.iron);
  c.box(x - 1, top - 2, x + 1, top - 1, I.ironLit);
  c.box(x + 1, top, x + 2, top + 2, I.iron);
  return a.item();
}

// The sock in the wind: one book for each of five winds, from hanging slack in a calm to standing straight out and
// snapping in a gale, each a loop of SOCK.seconds that comes round to its first drawing, so a book follows itself
// with no seam; the wind picks the book for each SOCK.seconds, mixing two neighbours between their winds, so the
// sock lifts and falls back as the wind gusts. The sock is five hoops of cloth, red, white, red, white, red, narrowing
// toward its tail, each hoop's angle down from the level its own (`droop` at the swivel, `sag` more a hoop) and swaying
// (`sway` degrees, `beats` times a loop, the tail behind the swivel). It blows out to the right [the owner: "Kan
// vinstruten vara åt andra hållet?"].
const SOCK = {seconds: 4, fps: 8, hoop: 3.2, widths: [2.2, 2, 1.8, 1.55, 1.3, 1.1],
  winds: [
    {name: "sockCalm", wind: 0, droop: 72, sag: 3, sway: 3, beats: 1},
    {name: "sockLight", wind: 2, droop: 46, sag: 6, sway: 6, beats: 2},
    {name: "sockFresh", wind: 5, droop: 24, sag: 5, sway: 7, beats: 3},
    {name: "sockStrong", wind: 9, droop: 9, sag: 3, sway: 6, beats: 4},
    {name: "sockGale", wind: 13, droop: 2, sag: 1, sway: 4, beats: 8},
  ]};
function windsock(ctx) {
  const {t, P} = ctx, I = P.iron, {x, top} = WINDSOCK;
  const frames = SOCK.seconds * SOCK.fps, o = [x + 1.5, top - 1.5];
  const x0 = x - 2, x1 = x + 24, y0 = top - 22, y1 = top + 4;
  for (const w of SOCK.winds) {
    flip(t, w.name, "iron", x1 - x0, y1 - y0, -x0, y1, frames, (k, c) => {
      let p = o;
      for (let h = 0; h < 5; h++) {
        const a = (w.droop + w.sag * h + w.sway * Math.sin(2 * Math.PI * (w.beats * k / frames) - 0.8 * h)) * Math.PI / 180;
        const d = [Math.cos(a), -Math.sin(a)], n = [Math.sin(a), Math.cos(a)];
        const q = [p[0] + d[0] * SOCK.hoop, p[1] + d[1] * SOCK.hoop];
        const wa = SOCK.widths[h], wb = SOCK.widths[h + 1];
        const quad = (s) => [[p[0] + n[0] * wa * s, p[1] + n[1] * wa * s], [q[0] + n[0] * wb * s, q[1] + n[1] * wb * s]];
        const [pa, qa] = quad(1), [pb, qb] = quad(-1);
        c.poly([pa, qa, qb, pb], h % 2 ? I.sockWhite : I.sockRed);
        // Its underside in shade.
        c.poly([pb, qb, [q[0], q[1]], [p[0], p[1]]], h % 2 ? I.sockWhiteShade : I.sockShade);
        p = q;
      }
    }, {fps: SOCK.fps, hold: true});
  }
  return {id: "windsock", anchor: {x: -x0, y: y1, fromRight: true}, variants: {
    sprites: SOCK.winds.map((w) => w.name),
    stops: SOCK.winds.map((w, i) => ({wind: w.wind, weights: SOCK.winds.map((_, j) => (j === i ? 1 : 0)), none: 0})),
    slotSeconds: SOCK.seconds, salt: 29,
  }};
}

// ---- the lamp on its post at the deck's end: the lantern's frame round the alarm's light ----
function drawLamp(ctx) {
  const {area, P, t} = ctx, I = P.iron, foot = PL.back - 2;
  const a = area("lampPost", "iron", LAMP.x0 - 6, foot - 1, LAMP.x1 + 6, LAMP.y1 + 12), c = a.c;
  const {x0, x1, y0, y1} = LAMP, mid = Math.round((x0 + x1) / 2);
  // The post: a foot, a shaft lit to the left, a collar under the lantern.
  c.box(POST, foot - 1, POST + 3, y0 - 2, I.key);
  c.box(POST - 3, foot, POST + 4, foot + 3, I.iron);
  c.box(POST - 3, foot + 2, POST + 1, foot + 3, I.ironLit);
  c.box(POST - 1, foot + 3, POST + 2, y0 - 4, I.ironMid);
  c.box(POST - 1, foot + 3, POST, y0 - 4, I.ironLit);
  c.box(POST + 1, foot + 3, POST + 2, y0 - 4, I.iron);
  c.box(POST - 2, foot + 14, POST + 3, foot + 16, I.iron);
  c.box(POST - 3, y0 - 5, POST + 4, y0 - 3, I.iron);
  // The lantern: a foot, corner bars, a bar down the glass, the glass narrower at its foot, a hat and a knob.
  c.box(x1 + 2, y0 - 3, x1 + 3, y1 + 1, I.key);
  c.box(x0 - 1, y0 - 3, x1 + 1, y0, I.iron);
  c.box(x0 - 2, y0, x0, y1, I.iron);
  c.box(x1, y0, x1 + 2, y1, I.iron);
  c.poly([[x0, y0], [x0 + 3, y0], [x0, y0 + 9]], I.iron);
  c.poly([[x1, y0], [x1 - 3, y0], [x1, y0 + 9]], I.iron);
  c.box(mid, y0, mid + 1, y1, I.iron);
  c.box(x0 - 2, y1, x1 + 2, y1 + 2, I.iron);
  c.box(x0 - 2, y1 + 1, mid, y1 + 2, I.ironLit);
  c.poly([[x0 - 4, y1 + 2], [x1 + 4, y1 + 2], [x1 - 3, y1 + 7], [x0 + 3, y1 + 7]], I.iron);
  c.poly([[x0 - 4, y1 + 2], [x0 + 2, y1 + 2], [x0 + 6, y1 + 7], [x0 + 3, y1 + 7]], I.ironMid);
  c.box(mid - 1, y1 + 7, mid + 2, y1 + 10, I.iron);
  const L = windowLamp(t, "lamp", "iron", LAMP, 0, 0, {glass: I.glass, glassLit: I.glassLit});
  return {item: a.item(), L};
}

// ---- the track: two rails just over the water, the sleepers under it, and to the left the rails going under ----
function drawTrack(ctx) {
  const {area, P} = ctx, W = P.water;
  const a = area("track", "water", -330, RAIL.near - 4, 0, RAIL.far + 3), c = a.c;
  for (let x = -247; x < -2; x += 10) {
    c.box(x, RAIL.near - 2, x + 3, RAIL.far + 2, W.sleeper);
    c.box(x, RAIL.far - 1, x + 1, RAIL.far + 2, W.sleeperLit);
  }
  for (const y of [RAIL.far, RAIL.near]) {
    c.box(-252, y - 1, 0, y, W.railWeb);
    c.box(-252, y, 0, y + 1, W.railTop);
    // Going under: shorter and shorter lengths of it, each nearer the water's own colour.
    let x = -252;
    [[13, 3], [10, 5], [7, 6], [5, 8], [3, 0]].forEach(([len, gap], q) => {
      c.box(x - len, y, x, y + 1, W["sink" + q]);
      if (q < 2) c.box(x - len, y - 1, x, y, W.sleeper);
      x -= len + gap;
    });
  }
  return [a.item()];
}
