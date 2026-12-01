// The lighthouse in detail: the rocks, the striped tower with its windows and door, and the top the owner chose at
// Checkpoint A, the faceted lantern (C): a gallery deck on curved brackets, a railing of posts with a cross in each
// bay, an octagonal lantern room of which three sides show, glazed in panes round a lens, a bell roof with a
// ventilator cowl, and a spire with a ball. It is printed as Lighthouse prints it: flat inks, and a key plate a pixel off
// register, down and to the right, under the solid masses (common.ts:335-343, keeper.ts:235-237). The tower's and
// the rocks' shading tones smoothly, as fyr's does pixel by pixel (sea.ts:169, 179): a run of opaque inks a column
// or a row each, eight steps from light to shade, meeting on whole pixels [the owner, after Task 22's Step 2: the
// halftone read as a coarse checker beside solar-clawd's smooth tone]. The top keeps its halftone.
//
// Lengths are scene pixels (1 pt). The lighthouse is fyr's at fyr's own point sizes (sea.ts:10-21, 166-200),
// what solar-clawd draws in points drawn here in scene pixels [the owner, Checkpoint B]: its unit s = 32, its body
// 5 s tall from its foot on the horizon to the deck line. It stands with its middle 115 from the right edge, so
// it keeps to the edge as the window changes size, and its middle falls on a pixel's edge. y in a place or an
// anchor is up from the horizon; inside a plate y runs down from its top.

const FYR = {
  s: 32,
  // The tower's middle, from the right edge [the owner, Checkpoint A].
  R: 115,
  // The sky's unit, solar-clawd's u on the owner's full-screen Mac: round(1964 px / 60) = 33 px, 16.5 pt. The engine
  // measures the sun, the moon, the clouds, the sea and the events in it, so beside the lighthouse, which keeps its
  // size, they are as solar-clawd draws them full screen in every window (ruling R38).
  u: 16.5,
};
// The deck line, up from the horizon: the tower's body, 5 s.
FYR.D = 5 * FYR.s;
// The deck's walking surface, 0.12 s over the deck line, where fyr's keeper stands on the gallery (keeper.ts:86,
// galleryAt), and the slab's underside 0.05 s under it (sea.ts:185): 6 thick.
FYR.DECK = FYR.D + Math.round(0.12 * FYR.s);
FYR.SLAB = FYR.DECK - (FYR.D - Math.round(0.05 * FYR.s));

// cozydev's man as the engine draws him: his box of 23 × 22 pt, which the app fills a pixel a point from his 1×
// sheets on every screen (plan 6, Checkpoint A). fyr's keeper was 24 × 16 (6 × 4 of his cells, floor(0.13 s) = 4 pt a cell); this man is
// narrower and taller. The top's lantern room is sized round him.
const MAN = {w: 23, h: 22};

// The rocks round the tower's foot: fyr's three ellipses (sea.ts:166-167), each [x, y, a, b] in units of s, x
// from the tower's middle, y up from the horizon, a and b its half width and half height.
const ROCK_ELLIPSES = [[-0.7, 0.05, 1.5, 0.6], [0.9, -0.05, 1.2, 0.45], [0.1, 0.25, 1.1, 0.55]];

// The rocks' top dx scene pixels from the tower's middle, up from the horizon; 0 where there is no rock.
function rockTopAt(dx) {
  let top = 0;
  for (const [ex, ey, ea, eb] of ROCK_ELLIPSES) {
    const q = (dx / FYR.s - ex) / ea;
    if (Math.abs(q) < 1) top = Math.max(top, (ey + eb * Math.sqrt(1 - q * q)) * FYR.s);
  }
  return top;
}

// The gallery deck's half width, fyr's 0.62 s (sea.ts:185), and its railing's, 0.6 s (sea.ts:186).
const DECK_HALF = Math.round(0.62 * FYR.s);
const RAIL_HALF = Math.round(0.6 * FYR.s);
// His frames are drawn for these heights, the engine's own (cozy.reach): the gallery's railing he gazes at the stars from.
const RAIL_TALL = cozy.reach.starRail;

// The hatch in the gallery's deck where the stairs come out, under his feet at `hatch`: an opening `w` wide from his
// left edge, and two leaves hinged at its ends, half of it long and 2 thick, that swing up and outward to `open`
// degrees, lying shut as a raised strip two rows high on the deck, with a pale handle where they meet. Its frames
// are `margin` wider either side, room for the leaves leaning out. The railing's two inner posts cross the strip
// 4 in from its ends, so it reads as one lid behind them. Its inks are the sketch's that the owner saw read: the red
// #e0584f, its shade #b8433f and the handle #ffe9a8. By night the lid and its shade go HATCH_NIGHT of the way toward
// the frame's inks, so the shut lid is no pink strip against the dark top [the owner, 2026-11-13: B].
const HATCH = {w: 24, margin: 4, open: 100, frames: 5};
const HATCH_NIGHT = 0.5;
const HATCH_INK = {lid: [0.8784, 0.3451, 0.3098], shade: [0.7216, 0.2627, 0.2471], handle: [1.0, 0.9137, 0.6588]};

// The lantern room, up from the deck's walking surface and out from the tower's middle, on whole pixels. Lighthouse's room
// is 0.72 s wide and 0.56 s tall (sea.ts:41, 23 × 18 pt), too narrow for him to stand behind; top C's glass is his
// width and a pixel and a half each side, 26 (his odd width rounded up to an even one, so the room's middle is the
// tower's), and his height and two over his head, 24, on a sill of 2, so the room is 3 wider than fyr's and 6
// taller. His sheet's lantern pose, his arms raised, reaches 1 over his box, within those 2; he stands outside the
// glass at the lantern, so the room never cuts him. Of the octagon three sides show: the front face between two
// corner posts, and a side face turned from you at each end, foreshortened to 3 pixels of glass.
const ROOM = {half: Math.ceil(MAN.w / 2) + 1, sill: 2, top: 2 + MAN.h + 2};
// The corner posts stand so each side face keeps its 3 pixels of glass inside the outer post.
ROOM.corner = ROOM.half - 5;
// Where the glass's lens sits: its middle, on a whole pixel, which the beam turns about.
ROOM.middle = Math.floor((ROOM.sill + ROOM.top) / 2);

// The tower's width `f` of the way up its body, from 1.2 s at its foot to 0.76 s at the deck (sea.ts:175).
function towerWidth(f) {
  return (1.2 - 0.44 * f) * FYR.s;
}

// The steps a smooth tone is printed in, from lit to shade.
const TONES = 8;

function smoothstep(a, b, x) {
  const t = Math.max(0, Math.min(1, (x - a) / (b - a)));
  return t * t * (3 - 2 * t);
}

// How far into the shade a point `dx` from the tower's middle is, where its half width is `half`: 0 lit to 1 in
// the deepest shade at its right edge, fyr's 1 − smoothstep(half, −0.3 half, dx) (sea.ts:179); as a tone, 0...7.
function towerShade(dx, half) {
  return 1 - smoothstep(half, -0.3 * half, dx);
}
function toneOf(shadeShare) {
  return Math.round(shadeShare * (TONES - 1));
}

// A convex polygon cut to one side of a level or plumb line: the points with p[axis] on the `keep` side of `value`
// (+1 above or right, −1 below or left), the crossing points added (Sutherland–Hodgman).
function clipPolygon(points, axis, value, keep) {
  const out = [];
  const inside = (p) => keep * (p[axis] - value) >= 0;
  for (let i = 0; i < points.length; i++) {
    const a = points[i], b = points[(i + 1) % points.length];
    const ina = inside(a), inb = inside(b);
    if (ina) out.push(a);
    if (ina !== inb) {
      const f = (value - a[axis]) / (b[axis] - a[axis]);
      out.push([a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f]);
    }
  }
  return out;
}

// A convex polygon cut to the band between two level or plumb lines; null when nothing is left.
function clipBand(points, axis, low, high) {
  const cut = clipPolygon(clipPolygon(points, axis, low, 1), axis, high, -1);
  return cut.length >= 3 ? cut : null;
}

// A convex shape printed in a smooth tone across it: cut into runs of whole columns (axis 0) or rows (axis 1) of the
// same tone, from `from` to `to`, `toneAt(middle of a column or row)` giving each its tone and `inkOf(tone)` its ink.
// The runs meet on whole pixels, so no seam shows between them.
function printToned(p, points, axis, from, to, toneAt, inkOf) {
  let start = Math.floor(from);
  while (start < Math.ceil(to)) {
    const tone = toneAt(start + 0.5);
    let end = start + 1;
    while (end < Math.ceil(to) && toneAt(end + 0.5) === tone) end += 1;
    const run = clipBand(points, axis, start, end);
    if (run) p.poly(run, inkOf(tone));
    start = end;
  }
}

// The halftone Lighthouse's plates shade with: dots 3 pixels apart turned 45°, the screen Task 0's way 4 printed the tower
// with and the owner chose [the owner, 2026-11-05]. `ramp` runs its level from 0 at (x0, y0) to `to` at (x1, y1).
function shade(x0, y0, x1, y1, to, from) {
  return cozy.screen(3, 45, from || 0, {x0, y0, x1, y1, to});
}

// The inks. Each is Lighthouse's colour as its shader prints it, against the sky where the part stands in the
// default 960 × 600 window: `v` of the way down it (the horizon is at 0.62, row 372; the tower's body spans rows
// 212–372, its top about 163–208, the rocks about 360–380).
// Every part keeps Lighthouse's own inks [the owner, Checkpoint A: "fyrs färger"], by night too, where most of them are
// lighter than the night sky behind them; theme check's R2 warns for them, and the owner has accepted it for the tower.
const SKY_AT = {tower: 0.49, top: 0.31, rocks: 0.61};
// How far the balcony's edge is lifted toward the tower's shaded white at full night (the top's ink 8).
const EDGE_AT_NIGHT = 1;

function lighthousePalettes(t) {
  const {mix, scale, tone, lift, dark, at, nightInk} = sky;
  const haze = 0.3;
  // fyr's indigo, hazed toward the sky behind (sea.ts:164).
  const indigo = (e, v) => mix(scale(tone(INK.indigo, e), dark(e)), at(e, v), haze);
  // The key plate's ink, solar-clawd's lifted indigo printed at 0.55 over the sky behind (common.ts:335,
  // keeper.ts:237), darkened by the night as the lighthouse is and fading out with it: the lifted indigo is lighter
  // than the night sky, and a light rim under the tower at night would read as a glow.
  const key = (e, v) => mix(at(e, v), scale(lift(INK.indigo, e), dark(e)), 0.55 * (1 - sky.night(e)));
  // A band of the tower `light` of the way lit, laid at 0.92 (sea.ts:178-180): 1 lit, 0.7 in its deepest shade.
  const band = (c, light) => (e) => {
    const sky0 = at(e, SKY_AT.tower);
    return mix(sky0, mix(scale(tone(scale(c, light), e), dark(e)), sky0, haze), 0.92);
  };
  const coral = [0.96, 0.36, 0.32], white = [0.97, 0.95, 0.9];
  const toned = (c, q) => band(c, 1 - 0.3 * q / (TONES - 1));
  // 1–8 the white from lit to shade, 9–16 the coral, 17–19 a window over the white's first three tones, 20–26 the
  // shut door over the coral's first seven (the indigo laid at 0.85 over the band, sea.ts:182, keeper.ts:254), 27
  // the key, 28 the dark inside the open door (keeper.ts:254), 29 the door's planks: its middle tone taken 0.45 of
  // the way to the dark inside, since the door's own seven tones lie too close together for a plank to read by day.
  t.palette("tower", sky.stops((e) => {
    const ind = indigo(e, SKY_AT.tower);
    const tones = (c) => Array.from({length: TONES}, (_, q) => toned(c, q)(e));
    const whites = tones(white), corals = tones(coral);
    // The shut door: Lighthouse's indigo hazed toward the coral it is laid over, not toward the sky, as keeperDoor's
    // `sky` is the tower there (keeper.ts:249-254), so the door is a purple, darker than the rocks.
    const doors = corals.slice(0, 7).map((c) => mix(c, mix(scale(tone(INK.indigo, e), dark(e)), c, haze), 0.85));
    const inside = scale(tone(INK.indigo, e), 0.55 * dark(e));
    return [
      ...whites, ...corals,
      ...whites.slice(0, 3).map((c) => mix(c, ind, 0.85)),
      ...doors,
      key(e, SKY_AT.tower),
      inside,
      mix(doors[3], inside, 0.45),
    ];
  }));
  // The rocks: 1–8 from the rock's ink on top to the tower's indigo toward the water (sea.ts:168-171), 9 the key.
  t.palette("rock", sky.stops((e) => {
    const sky0 = at(e, SKY_AT.rocks);
    const top = mix(sky0, mix(scale(tone([0.42, 0.4, 0.55], e), dark(e)), sky0, haze), 0.95);
    const wet = mix(sky0, indigo(e, SKY_AT.rocks), 0.95);
    return [...Array.from({length: TONES}, (_, q) => mix(top, wet, q / (TONES - 1))), key(e, SKY_AT.rocks)];
  }));
  // The top: 1 the frame (deck, railing, room, roof and spire, sea.ts:184-199), 2 the dark glass, 3 the side
  // panes, turned from you and darker, 4 the brass ball on the spire, 5 the frame in shade, 6 the key, 7 the lens,
  // 8 the balcony's edge, the frame by day and lifted toward the tower's white in its deepest shade as the night
  // comes (EDGE_AT_NIGHT of the way at full night), so that its floor still reads under the klump past the wall,
  // where the frame alone is hardly to be told from the night sky [the owner, 2026-11-11: "Ljusa upp, visa mig"].
  // 9–11 the hatch in the gallery's deck, in the keeper's inks as his things are: its lid's red, the red in shade,
  // and the pale handle. In the deck's blue a shut lid did not read at all; in the red it does [the owner, the
  // hatch's sketch: "tydlig lucka"].
  // Lighthouse's unlit glass is its indigo at 0.95, next to the frame's 0.9 hardly to be told from it; here the glass is
  // the indigo unhazed and darkened, as the inside of the room seen through it, so the panes read as glass, and the
  // lens inside is a shade lighter than the glass round it.
  t.palette("top", sky.stops((e) => {
    const sky0 = at(e, SKY_AT.top);
    const ind = indigo(e, SKY_AT.top);
    const frame = mix(sky0, ind, 0.9);
    const glass = mix(sky0, scale(tone(INK.indigo, e), 0.6 * dark(e)), 0.95);
    return [
      frame,
      glass,
      mix(sky0, scale(tone(INK.indigo, e), 0.45 * dark(e)), 0.95),
      nightInk(mix(INK.orange, INK.yellow, 0.55), e),
      mix(frame, glass, 0.6),
      key(e, SKY_AT.top),
      mix(glass, frame, 0.45),
      mix(frame, toned(white, TONES - 1)(e), EDGE_AT_NIGHT * sky.night(e)),
      mix(nightInk(HATCH_INK.lid, e), frame, HATCH_NIGHT * sky.night(e)),
      mix(nightInk(HATCH_INK.shade, e), mix(frame, glass, 0.6), HATCH_NIGHT * sky.night(e)),
      nightInk(HATCH_INK.handle, e),
    ];
  }));
  // The keeper's things, in his inks (keeper.ts:53-58, night.ts:53-148): 1 the post's wood, 2 the hammock's
  // blue, 3 its cream, the snore's z and the teapot, 4 the key's indigo (his lantern's frame), 5 the indigo paled
  // with cream (the teapot's shade), 6 his lantern's yellow glass and its glint, lifted as the sun is.
  const wood = mix(INK.orange, INK.indigo, 0.35);
  t.palette("keep", sky.stops((e) => [
    nightInk(wood, e), nightInk(INK.blue, e), nightInk(INK.cream, e), lift(INK.indigo, e),
    nightInk(mix(INK.indigo, INK.cream, 0.4), e), lift(INK.yellow, e),
  ]));
}

// The plates, and what the places and layers need from them: each plate's item, the glass's rect, the deck and
// the sill his feet stand on, and the hammock's spots.
function lighthousePlates(t) {
  const {s, R, D, DECK, SLAB} = FYR;

  // The rocks: fyr's three ellipses round the foot (sea.ts:166-171), cut 0.35 s under the horizon, as polygons
  // since a shape may not reach out of its plate; toned row by row from the rock's ink 0.6 s over the horizon to the
  // indigo 0.2 s under it, as fyr's smoothstep does (sea.ts:169), with the key under them.
  const left = Math.ceil(2.3 * s), right = Math.ceil(2.2 * s) + 1;
  const rockTop = Math.ceil(0.85 * s), rockBottom = Math.ceil(0.35 * s);
  const rock = t.plate("rock", "rock", left + right, rockTop + rockBottom + 1);
  const rx = (x) => left + x, ry = (y) => rockTop - y;
  const outline = (ex, ey, ea, eb, dx, dy) => {
    const pts = [];
    for (let k = 0; k < 40; k++) {
      const a = (k / 40) * 2 * Math.PI;
      const x = Math.max(-left, Math.min(right - 1, (ex + ea * Math.cos(a)) * s));
      const y = Math.min(rockTop, Math.max(-0.35 * s, (ey + eb * Math.sin(a)) * s));
      pts.push([rx(x) + dx, ry(y) + dy]);
    }
    return pts;
  };
  for (const [ex, ey, ea, eb] of ROCK_ELLIPSES) rock.poly(outline(ex, ey, ea, eb, 1, 1), TONES + 1);
  const wetAt = (row) => toneOf(smoothstep(0.6 * s, -0.2 * s, rockTop - row));
  for (const [ex, ey, ea, eb] of ROCK_ELLIPSES) {
    printToned(rock, outline(ex, ey, ea, eb, 0, 0), 1, 0, rockTop + rockBottom, wetAt, (q) => 1 + q);
  }

  // The tower: four bands, coral and white from the foot, each a taper between its rows toned column by column
  // across the tower, lit from 0.3 of its half width left of its middle to its deepest shade at its right edge, as
  // fyr's light falls off (sea.ts:179); a window in each white band, toned the same; and the key under the whole
  // tower. The arched door at its foot is the door's flipbook, which swings as he goes through it.
  const TW = 2 * Math.ceil(towerWidth(0) / 2) + 4, cx = TW / 2;
  const tower = t.plate("tower", "tower", TW, D);
  tower.taper(cx + 1, 1, D, towerWidth(1), towerWidth(1 / D), 27);
  for (let k = 0; k < 4; k++) {
    const top = D * (1 - (k + 1) / 4), bottom = D * (1 - k / 4);
    const coral = k % 2 === 0;
    const th = towerWidth((k + 1) / 4) / 2, bh = towerWidth(k / 4) / 2;
    const half = towerWidth((k + 0.5) / 4) / 2, mid = (top + bottom) / 2;
    const toneAt = (x) => toneOf(towerShade(x - cx, half));
    const quad = [[cx - th, top], [cx + th, top], [cx + bh, bottom], [cx - bh, bottom]];
    printToned(tower, quad, 0, cx - bh, cx + bh, toneAt, (q) => (coral ? 9 : 1) + q);
    // fyr's window: 0.18 s wide and 0.44 of the band tall (sea.ts:182), on whole pixels, 6 × 18.
    if (!coral) {
      const pane = [[cx - 3, mid - 9], [cx + 3, mid - 9], [cx + 3, mid + 9], [cx - 3, mid + 9]];
      printToned(tower, pane, 0, cx - 3, cx + 3, toneAt, (q) => 17 + Math.min(q, 2));
    }
  }
  // The plinth: the foot steps out a point either side over its last 12 pt, as solar-clawd's tower stands on the
  // rocks (seen at 4× in compare's island crop), in the coral's tones, its key a point to the right.
  const footHalf = towerWidth(0) / 2, plinthHalf = footHalf + 1, plinthTall = 12;
  tower.box(cx + plinthHalf, D - plinthTall + 1, 1, plinthTall - 1, 27);
  const plinth = [[cx - plinthHalf, D - plinthTall], [cx + plinthHalf, D - plinthTall], [cx + plinthHalf, D], [cx - plinthHalf, D]];
  printToned(tower, plinth, 0, cx - plinthHalf, cx + plinthHalf, (x) => toneOf(towerShade(x - cx, footHalf)), (q) => 9 + q);

  // The door: 0.85 s wide, a box up to its spring and a half circle over it, 0.9 s tall in all (keeper.ts:245-248),
  // shut in the indigo over the coral, toned across as the band behind it is. It is two leaves hung at the jambs
  // [the owner, the door's sketch: D1, "två trä dörrar med hängande metall grejer som handtag"], which swing out toward
  // you, each narrower as it turns, with the dark inside between them and the key along each leaf's free edge
  // (keeper.ts:252-256). On each leaf, planks slant up from the leaves' meeting edge to the jamb [the owner: "kör på
  // D3s sträck"], in their own darker ink, and a ring hangs near the meeting edge in the tower's pale white; no
  // hinges [the owner: "ta bort de svarta grejerna"]. Wide open, each leaf is still a strip 3 wide at its jamb, so the
  // open door reads as two leaves and not as a hole. Seven frames from shut to wide open; the walker says how far open
  // it stands.
  const doorHalf = 0.425 * s, spring = 0.9 * s - doorHalf;
  const DW = 2 * Math.ceil(doorHalf) + 4, DH = Math.ceil(0.9 * s) + 1, dcx = DW / 2;
  const doorShape = [[dcx - doorHalf, DH], [dcx - doorHalf, DH - spring]];
  for (let k = 1; k < 16; k++) {
    const a = Math.PI * (1 - k / 16);
    doorShape.push([dcx + doorHalf * Math.cos(a), DH - spring - doorHalf * Math.sin(a)]);
  }
  doorShape.push([dcx + doorHalf, DH - spring], [dcx + doorHalf, DH]);
  const doorHalfWidth = towerWidth(0.125) / 2;
  const doorTone = (x) => toneOf(towerShade(x - dcx, doorHalfWidth));
  const DOOR_FRAMES = 7;
  const DOOR_INK = {leaf: 20, key: 27, inside: 28, plank: 29, ring: 5, ringHole: 23};
  // Where each ring hangs: `across` of the way from its jamb to the meeting edge, its middle `up` rows over the sill.
  const RING = {across: 0.6, up: 9};
  // The arch's row over a column of the frame.
  const archY = (x) => DH - spring - Math.sqrt(Math.max(0, doorHalf * doorHalf - (x - dcx) * (x - dcx)));
  t.flipbook("door", "tower", DW, DH, DOOR_FRAMES, (k, f) => {
    const open = k / (DOOR_FRAMES - 1);
    const w = Math.max(3, doorHalf * Math.cos(open * Math.PI / 2));
    if (k > 0) f.poly(doorShape, DOOR_INK.inside);
    for (const side of [-1, 1]) {
      const jamb = dcx + side * doorHalf, free = jamb - side * w;
      const lo = Math.min(jamb, free), hi = Math.max(jamb, free);
      const leaf = clipBand(doorShape, 0, lo, hi);
      if (!leaf) continue;
      // An open leaf is turned from the light, a tone darker.
      printToned(f, leaf, 0, lo, hi, doorTone, (q) => DOOR_INK.leaf + Math.min(q + (k > 0 ? 1 : 0), 6));
      // A point `share` of the way across the leaf from its jamb.
      const at = (share) => jamb - side * w * share;
      // The planks, every 4 rows, rising 5 rows over the shut leaf's width from the meeting edge to the jamb.
      if (w > 4) {
        for (let y = DH - 2; y > DH - spring - 8; y -= 4) {
          const x0 = at(0.93), x1 = at(0.1), y1 = y - 5 * w / doorHalf;
          if (y1 > archY(x1) + 1.5 && y > archY(x0) + 1.5) f.line(x0, y, x1, y1, 1, DOOR_INK.plank);
        }
      }
      // The ring, hanging from a pin, near the meeting edge; narrower as the leaf turns.
      if (w > 6) {
        const x = at(RING.across), y = DH - RING.up, squeeze = Math.min(1, w / doorHalf + 0.25);
        f.box(x - 0.5, y - 3, 1, 1.5, DOOR_INK.ring);
        f.ellipse(x, y, 2.2 * squeeze, 2.2, DOOR_INK.ring);
        f.ellipse(x, y, 1.1 * squeeze, 1.1, DOOR_INK.ringHole);
      }
      if (k > 0) f.line(free, Math.max(archY(free), 0.5) + 0.5, free, DH - 0.5, 1, DOOR_INK.key);
    }
    // Shut, the crack between the two leaves.
    if (k === 0) f.line(dcx, archY(dcx) + 1, dcx, DH - 0.5, 1, DOOR_INK.inside);
  }, {fps: 24});

  // The hatch, frame 0 shut to the last wide open; the walker swings it from the way at `hatch` (routine.js). Seen
  // edge-on, as the deck is, each leaf is a bar half its opening long and 2 thick that turns about its top outer corner, its
  // underside in the shade and the handle on its top face at its free end; shut, the two lie end to end on the deck
  // with the handle's two halves meeting in the middle. Open, the opening shows dark in the deck's edge under him, and
  // the leaves' foot stands on a short coaming. The opening starts at his left edge at the hatch; the frame's rows run
  // from the leaves' tips, wide open, down to the deck's walking surface (row S) and 2 into the deck.
  const L = HATCH.w / 2, S = L + 3, M = HATCH.margin, HW = HATCH.w + 2 * M;
  const LID = 9, LID_SHADE = 10, HANDLE = 11, HOLE = 2;
  t.flipbook("hatch", "top", HW, S + 2, HATCH.frames, (k, f) => {
    const a = (HATCH.open * Math.PI / 180) * k / (HATCH.frames - 1);
    // A convex quad on whole pixels: every pixel whose middle lies inside it, so a leaf's edges step as it tilts and
    // are never soft [the owner, 2026-11-13: B].
    const pixels = (pts, i) => {
      const inside = (x, y) => {
        let sign = 0;
        for (let j = 0; j < pts.length; j++) {
          const [ax, ay] = pts[j], [bx, by] = pts[(j + 1) % pts.length];
          const c = (bx - ax) * (y - ay) - (by - ay) * (x - ax);
          if (Math.abs(c) < 1e-9) continue;
          if (sign === 0) sign = Math.sign(c);
          else if (Math.sign(c) !== sign) return false;
        }
        return true;
      };
      // Each row's run of inside pixels is one box, so a frame keeps well within the shapes a frame may have. A
      // quad too small to hold any pixel's middle (the handle, a pixel square, at some angles) still gets the pixel
      // under its middle, so it never blinks out between two drawings.
      const xs = pts.map((q) => q[0]), ys = pts.map((q) => q[1]);
      let drawn = false;
      for (let y = Math.floor(Math.min(...ys)); y < Math.ceil(Math.max(...ys)); y++) {
        let from = null;
        const x1 = Math.ceil(Math.max(...xs));
        for (let x = Math.floor(Math.min(...xs)); x < x1; x++) {
          const hit = inside(x + 0.5, y + 0.5);
          if (hit && from === null) from = x;
          if (!hit && from !== null) {
            f.box(from, y, x - from, 1, i);
            drawn = true;
            from = null;
          }
        }
        if (from !== null) {
          f.box(from, y, x1 - from, 1, i);
          drawn = true;
        }
      }
      if (!drawn) {
        const mx = xs.reduce((a, b) => a + b) / xs.length, my = ys.reduce((a, b) => a + b) / ys.length;
        f.box(Math.floor(mx), Math.floor(my), 1, 1, i);
      }
    };
    for (const side of [-1, 1]) {
      // Along the leaf from its hinge, and across it toward its underside, mirrored for the right leaf.
      const u = [-side * Math.cos(a), -Math.sin(a)], w = [-side * Math.sin(a), Math.cos(a)];
      const p0 = [side < 0 ? M : M + HATCH.w, S - 2];
      const at = (along, across) => [p0[0] + along * u[0] + across * w[0], p0[1] + along * u[1] + across * w[1]];
      const bar = (a0, a1, c0, c1) => [at(a0, c0), at(a1, c0), at(a1, c1), at(a0, c1)];
      pixels(bar(0, L, 0, 1), LID);
      pixels(bar(0, L, 1, 2), LID_SHADE);
      pixels(bar(L - 1, L, -1, 0), HANDLE);
      if (k > 0) f.box(side < 0 ? M : M + HATCH.w - 2, S - 2, 2, 2, LID_SHADE);
    }
    if (k > 0) f.box(M, S, HATCH.w, 2, HOLE);
  }, {fps: 24});

  // The top, in plates of PW × PH laid over the tower's head, y up from the deck's walking surface and x out from
  // the tower's middle: the glass (shown while the lantern is off; lit, the beam's lamp fills its rect evenly in the
  // light's colour, as fyr's glass is filled, sea.ts:192-194), the top (the deck on its brackets, the room's frame,
  // the roof and the spire, over the beam and under the man), and the railing (over the man, who stands behind it on
  // the gallery, at the lantern too, outside the glass with the lit lantern behind him).
  // Above the deck the plates reach the spire's tip, which stands 16 over the room's top (the cornice 2, the bell
  // 6, the cowl and the ball 6, the spire 2), and a pixel more.
  const ABOVE = ROOM.top + 17, below = SLAB + 12;
  const PW = 2 * DECK_HALF + 8, PH = ABOVE + below;
  const X = (x) => PW / 2 + x, Y = (y) => ABOVE - y;
  const glass = t.plate("glass", "top", PW, PH);
  const top = t.plate("top", "top", PW, PH);
  const rail = t.plate("rail", "top", PW, PH);
  // A box from (x0, y0) to (x1, y1), y up; a level or plumb bar is a box on whole pixels, so it is solid.
  const box = (p, x0, y0, x1, y1, i, sc) => p.box(X(x0), Y(y1), x1 - x0, y1 - y0, i, sc);
  // The key plate's copy of a box, a pixel right and a pixel down.
  const keyBox = (x0, y0, x1, y1) => box(top, x0 + 1, y0 - 1, x1 + 1, y1 - 1, 6);

  // The deck's slab, its top his walking surface, carried on two brackets curving out from the tower's sides to the
  // deck's ends, seen in profile. fyr's deck is a plain band (sea.ts:185). The slab, the sill and the cornice are
  // shaded only toward their right ends, where a screen over a band a few pixels tall would read as a mesh.
  const tw = towerWidth(1) / 2;
  const deep = 10, under = -SLAB;
  const bracket = (side, dx, dy) => {
    const pts = [[X(side * tw) + dx, Y(under) + dy]];
    for (let k = 0; k <= 8; k++) {
      const a = (Math.PI / 2) * k / 8;
      pts.push([X(side * (DECK_HALF - 1 - (DECK_HALF - 1 - tw) * Math.sin(a))) + dx, Y(under - deep + deep * Math.cos(a)) + dy]);
    }
    pts.push([X(side * tw) + dx, Y(under - deep) + dy]);
    return pts;
  };
  // Under everything on the top, its key: the slab, the brackets, the room, the cornice and the roof.
  for (const side of [-1, 1]) top.poly(bracket(side, 1, 1), 6);
  keyBox(-DECK_HALF, under, DECK_HALF, 0);
  // The room's own key is only its sliver right of the room and the sill: a copy of the whole room would cover
  // the glass, which lies under this plate.
  box(top, ROOM.half, ROOM.sill - 1, ROOM.half + 1, ROOM.top - 1, 6);
  box(top, ROOM.half + 1, 0, ROOM.half + 2, ROOM.sill - 1, 6);
  for (const side of [-1, 1]) {
    top.poly(bracket(side, 0, 0), 1);
    top.poly(bracket(side, 0, 0), 5, shade(X(0), Y(under), X(0), Y(under - deep), side > 0 ? 1 : 0.6, side > 0 ? 0.4 : 0));
  }
  box(top, -DECK_HALF, under, DECK_HALF, 0, 1);
  box(top, 6, under, DECK_HALF, 0, 5, shade(X(6), 0, X(DECK_HALF), 0, 0.8));
  box(top, -DECK_HALF, under, DECK_HALF, under + 1, 5);
  // The room: its sill, and the glass's frame (the outer posts where the side faces end, the two corner posts where
  // they turn, two astragals dividing the front face into three panes and a transom a third of the way down).
  const H = ROOM.half, C = ROOM.corner;
  box(top, -H - 1, 0, H + 1, ROOM.sill, 1);
  box(top, 6, 0, H + 1, ROOM.sill, 5, shade(X(6), 0, X(H + 1), 0, 0.8));
  const frame = (p, ink) => {
    for (const side of [-1, 1]) {
      box(p, side < 0 ? -H : H - 1, ROOM.sill, side < 0 ? -H + 1 : H, ROOM.top, ink);
      box(p, side < 0 ? -C - 1 : C - 1, ROOM.sill, side < 0 ? -C + 1 : C + 1, ROOM.top, ink);
      box(p, side < 0 ? -3 : 2, ROOM.sill, side < 0 ? -2 : 3, ROOM.top, ink);
    }
    box(p, -H, ROOM.top - 5, H, ROOM.top - 4, ink);
  };
  frame(top, 1);
  // The cornice over the glass, the bell roof flaring out past it to its eave, shaded by a screen to the right and
  // dark under its eave, the ventilator cowl, the brass ball and the spire. The tip stands 42 over the deck, 206
  // over the horizon, against fyr's 198.4 (its finial, sea.ts:199): the room is 6 taller than fyr's for his height.
  const cornice = ROOM.top, roof = cornice + 2, bellTall = 6, eave = H + 3;
  // The bell's half width `f` of the way up it, from its eave to the cowl's foot.
  const bellHalf = (f) => eave - (eave - 3) * (0.5 - 0.5 * Math.cos(Math.PI * f));
  const bell = [];
  for (let k = 0; k <= 12; k++) {
    const f = k / 12;
    bell.push([X(bellHalf(f)), Y(roof + bellTall * f)]);
  }
  for (let k = 12; k >= 0; k--) bell.push([PW - bell[k][0], bell[k][1]]);
  top.poly(bell.map(([x, y]) => [x + 1, y + 1]), 6);
  keyBox(-H - 2, cornice, H + 2, roof);
  box(top, -H - 2, cornice, H + 2, roof, 1);
  box(top, 6, cornice, H + 2, roof, 5, shade(X(6), 0, X(H + 2), 0, 0.8));
  top.poly(bell, 1);
  top.poly(bell, 5, shade(X(0), 0, X(eave), 0, 0.9));
  box(top, -eave, roof, eave, roof + 1, 5);
  const cowl = roof + bellTall;
  box(top, -2, cowl - 1, 2, cowl + 1, 1);
  top.ellipse(X(0), Y(cowl + 1.5), 3.5, 1.5, 1);
  top.ellipse(X(0), Y(cowl + 1.5), 3.5, 1.5, 5, shade(X(-1), 0, X(3.5), 0, 1));
  top.ellipse(X(0), Y(cowl + 4.5), 1.5, 1.5, 4);
  top.taper(X(0), Y(ABOVE - 1), Y(cowl + 6), 0.5, 1.5, 1);

  // The glass, dark, its side panes darker still, and the lens inside it: a tall drum of prisms on a pedestal,
  // between the astragals; lit, the lamp's light fills the glass instead.
  box(glass, -H, ROOM.sill, H, ROOM.top, 2);
  box(glass, -H, ROOM.sill, -C, ROOM.top, 3);
  box(glass, C, ROOM.sill, H, ROOM.top, 3);
  box(glass, -1, ROOM.sill, 1, ROOM.middle - 4, 7);
  glass.ellipse(X(0), Y(ROOM.middle + 1), 4, 6, 7);
  for (const dy of [-2, 1, 4]) box(glass, -4, ROOM.middle + dy, 4, ROOM.middle + dy + 1, 2);

  // The railing: posts on whole pixels at the deck's ends and in front of the room's corner posts, so none stands
  // across the glass's front face, and a rail along their tops. It is low and open, no cross in its bays, so the man
  // on the gallery shows from his middle up (Checkpoint A, the owner, 2026-11-09; it was 10 tall with a cross in each
  // bay). fyr's railing is posts 0.3 s apart and a rail 0.38 s over the deck line (sea.ts:186-188).
  const railTall = RAIL_TALL, rails = [-RAIL_HALF, -ROOM.corner, ROOM.corner - 1, RAIL_HALF - 1];
  for (const x of rails) box(rail, x, 0, x + 1, railTall, 1);
  box(rail, -RAIL_HALF, railTall - 1, RAIL_HALF, railTall, 1);

  // The hammock's post on the rocks right of the tower, 2 s out from its middle (night.ts:92-104), standing day
  // and night, and the hammock slung from a ring in the tower's wall to it, its bed 1.28 s out, 0.84 s wide
  // (night.ts:14, 107-131), shown while he sleeps.
  const postX = 2 * s, postTop = 0.9 * s, ringX = 0.56 * s;
  const postAbove = Math.ceil(postTop + 0.12 * s) + 1, postBelow = Math.ceil(0.15 * s) + 1;
  const post = t.plate("post", "keep", 6, postAbove + postBelow);
  // Its top 0.12 s over where the rope is tied, its foot 0.15 s into the water.
  post.line(3, postAbove - (postTop + 0.12 * s), 3, postAbove + 0.15 * s, 2, 1);
  const bedX = 1.28 * s, span = 0.42 * s, bedLow = 0.25 * s, ends = 0.6 * s;
  const HX = ringX - 4, HY = postTop + 6;  // the hammock plate's left edge from the middle, its top up
  const hammock = t.plate("hammock", "keep", Math.ceil(postX - ringX) + 8, Math.ceil(HY - bedLow) + 12);
  const hx = (x) => x - HX, hy = (y) => HY - y;
  const lip = [], sag = [];
  for (let k = 0; k <= 12; k++) {
    const q = -1 + (2 * k) / 12, drop = 1 - q * q;
    const x = bedX + q * span;
    const u = ends + (bedLow - ends) * drop;
    sag.push([hx(x), hy(u)]);
    lip.push([hx(x), hy(u + 0.05 * s + 0.08 * s * drop)]);
  }
  hammock.poly(lip.concat(sag.reverse()), 2);
  hammock.line(hx(ringX), hy(postTop), hx(bedX - span), hy(ends), 1.5, 3);
  hammock.line(hx(postX), hy(postTop), hx(bedX + span), hy(ends), 1.5, 3);

  // Where each item stands: plates anchored by their top left from the right edge, y up from the horizon.
  const anchor = (x, y) => ({x: Math.round(x), y: Math.round(y), fromRight: true});
  const head = anchor(R + PW / 2, DECK + ABOVE);
  return {
    items: {
      rock: {id: "rock", plate: "rock", anchor: anchor(R + left, rockTop)},
      tower: {id: "tower", plate: "tower", anchor: anchor(R + cx, D)},
      door: {id: "door", sprite: "door", anchor: anchor(R + dcx, DH), door: "door"},
      hatch: {id: "hatch", sprite: "hatch", anchor: {x: placeAt(0, DECK).x + M, y: placeAt(0, DECK).y + S, fromRight: true}, door: "hatch"},
      glass: {id: "glass", plate: "glass", anchor: head, when: ["not-lit"]},
      top: {id: "top", plate: "top", anchor: head},
      rail: {id: "rail", plate: "rail", anchor: head},
      post: {id: "post", plate: "post", anchor: anchor(R - postX + 3, postAbove)},
      hammock: {id: "hammock", plate: "hammock", anchor: anchor(R - HX, HY), when: ["asleep"]},
    },
    // The glass, up from the deck's walking surface: its rect, the lens at its middle.
    glass: {x: -ROOM.half, w: 2 * ROOM.half, bottom: ROOM.sill, top: ROOM.top},
    // Where his feet stand on the deck, and the room's sill, up from the horizon.
    deck: DECK, sill: DECK + ROOM.sill, deckHalf: DECK_HALF,
    hammock: {x: bedX, y: bedLow, postX, postTop, ringX},
    // Where the rain lands hard on the top, each a level line: its half length out from the tower's middle and its
    // row, up from the horizon. The roof's is across the bell's shoulder, a third of the way up it, as long as the
    // columns that are wholly roof there; the gallery's is the deck's walking surface from end to end, so in a storm
    // the rain splashes at his feet and not across his face, as it would on the railing's top rail.
    roof: {half: Math.floor(bellHalf(1 / 3)), y: DECK + roof + bellTall / 3},
    gallery: {half: DECK_HALF, y: DECK},
  };
}

// A polygon cut to one side of the line through `a` and `b`: the points to the right of the way from a to b in the
// plate (y down) are kept when `keep` is 1, those to the left when it is -1.
function clipLine(points, a, b, keep) {
  const side = (p) => keep * ((b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0]));
  const out = [];
  for (let i = 0; i < points.length; i++) {
    const p = points[i], q = points[(i + 1) % points.length];
    const sp = side(p), sq = side(q);
    if (sp >= 0) out.push(p);
    if ((sp >= 0) !== (sq >= 0)) {
      const f = sp / (sp - sq);
      out.push([p[0] + (q[0] - p[0]) * f, p[1] + (q[1] - p[1]) * f]);
    }
  }
  return out;
}

// The islet: a small skerry of its own before the island's right end, in the sea strip, with a jetty over from the
// island's lower right edge and the garden's ground along its top (the design, "Holmen"; the tilted slab, picked from
// three drawn alternatives in step 3). Its top is level at 19 under the horizon from its left end to 62 right of the
// tower's middle, so that its rim crosses the whole jetty on one row, and from there a straight slope to 23.5 under
// the horizon at its right end, where it dips into the sea; its strata show as bands along the top, and it is cut 36
// under the horizon, 3 inside the window's right edge. His tea table and its bench stood at its left until the tea
// moved up to the balcony (the follow-up to step 3); the jetty is his way to the garden and to where he conjures.
//
// The jetty (the owner's pick after four rounds, "A, the rim over the deck"; .claude/skills/cozydev-theme/perspective.md
// has why). The islet stands lower in the picture than the rock, so nearer, so what joins them runs toward the
// viewer: the jetty is drawn as a top that runs plumb down the picture, one width from end to end, its boards level
// rows, from the rock's lower edge over 8 rows of open water and in under the islet's rim. It is one plate of the
// `land` layer, behind him, in the tower's coral, toned across from lit at the left, with the key a pixel right; the
// islet's rock is a plate of the `front` layer and lies over the jetty's end from the row his boots stand on at its
// foot, so no board lies on the garden's ground. The rock reaches no higher than that row where he walks, so the
// layer never covers him.
//
// What the storm's sea decides: its sprites are in `props`, drawn over `land`. The breakers at the rock's right end
// reach down to 9 under the horizon at the jetty's columns, so the deck begins there, and the whitecaps' second row
// ends left of the jetty (storm.js, JETTY_LEFT_OF). The whitecaps' lower rows and the shark's fin pass behind the
// islet as the sea behind it does.
//
// The garden begins 68 right of the tower's middle: a mushroom's sprite reaches up to 3 left of the garden's left
// end, and the jetty's right edge with its key is at 62, so no mushroom stands on or before a board, nor before him
// as he stands at the jetty's foot (his body is at 47 to 60).

// The jetty's details, which the owner asked for with a "kanske" (2026-11-11): a mooring post on the rock at the deck's
// far left corner, a pale cap on the post and on both piles, and the second board's end a pixel short. 1 draws them, 0
// leaves the jetty plain; nothing else reads it.
const JETTY_DETAILS = 1;

function isletPlates(t) {
  const {R} = FYR;
  // The islet stood 5 rows higher, 8 to 13 under the rock's lower edge with no open water between; DROP is how far
  // it was moved down, and the shapes below are given as it stood and moved by it. EXT is how far its left end was
  // drawn out, to reach past the jetty's left side.
  const DROP = 5, EXT = 6;
  const RIM = -14 - DROP, CUT = -31 - DROP, FLAT = 62;
  // The ground's row at dx: level from the left end to FLAT, then sloping down to the right. The mushrooms stand on
  // it, and his boots at the jetty's foot.
  const slope = 5 / 54;
  const topAt = (dx) => RIM - Math.max(0, dx - FLAT) * slope;
  const ground = (dx) => Math.round(topAt(dx));

  // The rock's plate: from L to L + W right of the tower's middle, from UP over the horizon down past the cut.
  const L = 38 - EXT, W = R - 1 - L, UP = -10 - DROP, H = UP - CUT + 2;
  const rock = t.plate("isletRock", "rock", W, H);
  const X = (dx) => dx - L, Y = (y) => UP - y;
  // A shape given as the islet stood before it was moved down.
  const P = (pts) => pts.map(([dx, y]) => [X(dx), Y(y - DROP)]);
  const ink = (q) => 1 + Math.max(0, Math.min(TONES - 1, q));
  // A box from (x0, y0) to (x1, y1), y up, on whole pixels.
  const box = (x0, y0, x1, y1, i) => rock.box(X(x0), Y(y1 - DROP), x1 - x0, y1 - y0, i);
  // The key plate's copy of a shape, a pixel right and a pixel down.
  const key = (pts) => rock.poly(pts.map(([x, y]) => [x + 1, y + 1]), TONES + 1);
  const top0 = (dx) => topAt(dx) + DROP;

  // The slab in two pieces side by side, the level part and the tilted one, so that the strata run level over the one
  // and along the tilt over the other.
  const slab = P([[51 - EXT, -14], [FLAT, -14], [110.5, top0(110.5)], [112, -21.5], [112, -31], [45.5 - EXT, -31],
    [46.4 - EXT, -26], [48.4 - EXT, -18], [49.6 - EXT, -14.9]]);
  const level = clipBand(clipBand(slab, 0, X(0), X(FLAT)) || [], 1, Y(RIM), H);
  const tilted = clipPolygon(slab, 0, X(FLAT), 1);
  key(level);
  key(tilted);
  // The strata: bands parallel to the top, each from d0 to d1 deep measured straight down, from lit to shade.
  const bands = [[0, 1, 0], [1, 3, 1], [3, 5, 2], [5, 6, 4], [6, 9, 3], [9, 10, 5], [10, 13, 4], [13, 14, 6], [14, 30, 5]];
  for (const [d0, d1, tone] of bands) {
    const flat = clipBand(level, 1, Y(RIM - d0), Y(RIM - d1));
    if (flat) rock.poly(flat, ink(tone));
    const upper = [[X(FLAT), Y(topAt(FLAT) - d0)], [X(115), Y(topAt(115) - d0)]];
    const lower = [[X(FLAT), Y(topAt(FLAT) - d1)], [X(115), Y(topAt(115) - d1)]];
    const band = clipLine(clipLine(tilted, upper[0], upper[1], 1), lower[0], lower[1], -1);
    if (band.length >= 3) rock.poly(band, ink(tone));
  }
  // The wet rows at the water, and the facet in shade at the right end.
  const wet = clipBand(slab, 1, Y(-28 - DROP), Y(CUT));
  if (wet) printToned(rock, wet, 1, Y(-28 - DROP), Y(CUT), (row) => (row < Y(-29.5 - DROP) ? 6 : 7), ink);
  const facet = clipBand(P([[107.5, top0(107.5) - 1], [110.5, top0(110.5)], [112, -21.5], [112, -31], [105, -31]]), 1, 0, Y(-28 - DROP));
  if (facet) rock.poly(facet, ink(5));
  // Two cracks across the strata, and a stone in the water before the left end, toned row by row to the wet indigo
  // at the cut.
  box(73, -22, 74, -17, ink(5));
  box(93, -27, 94, -22, ink(6));
  const stone = P([[39, -31], [39.6, -29.2], [41.5, -28.2], [43.6, -28.6], [44.6, -31]].map(([x, y]) => [x - EXT, y]));
  key(stone);
  printToned(rock, stone, 1, 0, H, (row) => Math.round(4 + 3 * smoothstep(Y(-16 - DROP) - 1, Y(CUT), row)), ink);
  box(41 - EXT, -29, 43 - EXT, -28, ink(2));

  // The jetty. `plank` is the line the middle of his feet walks, plumb, from the deck's far end on the rock's lower
  // edge (FAR) to the islet's rim; the places keep the plank's names.
  const FAR = -10, TOP = FAR + 1;
  const plank = {from: [54, FAR], to: [54, RIM]};
  // The deck's columns: the middle of his feet is at 53.5, his body 6.5 either side of it, so the deck is wide enough
  // for both his boots and a pixel wider than he is either side.
  const X0 = 46, X1 = 61, PITCH = 4;
  // The tower's inks: its shaded white, its coral toned in five from lit to shade, a deeper coral for a seam, the
  // door's purple lit and in shade, and the key.
  const WHITE = 1, CORAL = 9, DOOR = 20, KEY = 27;
  const SEAM = CORAL + 7, PILE_LIT = DOOR + 1, PILE_SHADE = DOOR + 6, PALE = WHITE + 5;
  // The deck goes on two rows under the islet's rim, where the rock's plate covers it.
  const LOW = RIM - 2;
  const PL = X0 - 4, PUP = TOP + 6;
  const deck = t.plate("isletPlank", "tower", X1 - X0 + 9, PUP - LOW);
  const board = (x0, y0, x1, y1, i) => deck.box(x0 - PL, PUP - y1, x1 - x0, y1 - y0, i);
  // A row of a board from x0 to x1, toned across in runs of whole columns, lit at the left, in shade at the right.
  const lit = (y, x0, x1) => {
    const inkAt = (x) => CORAL + 1 + Math.round(4 * (x + 0.5 - X0) / (X1 - X0));
    let from = x0;
    while (from < x1) {
      let to = from + 1;
      while (to < x1 && inkAt(to) === inkAt(from)) to += 1;
      board(from, y, to, y + 1, inkAt(from));
      from = to;
    }
  };
  // A post or a pile, 2 wide: a lit column and a shade column, the key a pixel right and down, and with the details a
  // pale cap.
  const post = (x, foot, head) => {
    board(x + 2, foot - 1, x + 3, head - 1, KEY);
    board(x, foot, x + 1, head, PILE_LIT);
    board(x + 1, foot, x + 2, head, PILE_SHADE);
    if (JETTY_DETAILS) board(x, head - 1, x + 2, head, PALE);
  };
  // The pair of piles mid-span, where the water shows, just outside each side; the left one first, so that its key is
  // under the deck. Then the key down the deck's right side, and the boards: three lit rows and a seam, counted from
  // the far end so that the first board is whole. With the details the second board's left end is a pixel short, and
  // the left pile's key shows in the notch.
  const PILES = [-17, -12];
  post(X0 - 2, PILES[0], PILES[1]);
  board(X1, LOW, X1 + 1, TOP - 1, KEY);
  for (let y = TOP - 1; y >= LOW; y--) {
    const n = TOP - 1 - y;
    if (n % PITCH === PITCH - 1) board(X0, y, X1, y + 1, SEAM);
    else lit(y, X0 + (JETTY_DETAILS && Math.floor(n / PITCH) === 1 ? 1 : 0), X1);
  }
  post(X1, PILES[0], PILES[1]);
  // The mooring post, on the rock at the deck's far left corner, 6 tall: left of his body as he steps onto the deck.
  if (JETTY_DETAILS) post(X0 - 3, FAR, FAR + 6);

  const anchor = (dx, y) => ({x: Math.round(R - dx), y: Math.round(y), fromRight: true});
  return {
    items: {
      rock: {id: "isletRock", plate: "isletRock", anchor: anchor(L, UP)},
      jetty: {id: "isletPlank", plate: "isletPlank", anchor: anchor(PL, PUP)},
    },
    // The jetty's two ends, the garden's two ends along the top, and the ground's row at a spot.
    plank, garden: [68, 108], ground,
    // Where the rain lands hard on the islet: along its tilted top, where the mushrooms stand. A land is a straight
    // line, and one from end to end lay over the level part's corner [the owner, 2026-11-13: B].
    top: {from: [FLAT, ground(FLAT)], to: [110, ground(110)]},
  };
}

// The balcony at the tower's lower window, where he has his tea (the follow-up to step 3, the owner's pick of three
// baked alternatives: D, the draft, with the gallery's railing). It is built as the gallery is, in the top's palette:
// a slab 3 thick on a bracket curving out from the tower's left wall, its key a pixel off register, in the land layer
// over the tower; and an open railing before him, 6 tall where the gallery's is 8 [the owner, 2026-11-12: "Jag gillar
// med räcket sänkt till 6"], so that he leans on it with his elbow and his mug stands on its top. Its floor is 50 over
// the horizon, a point under the window's sill, and runs from 43 left of the tower's middle, across the tower's front,
// to 3 past its right wall: the fish line and the hammock's ring are on the right. He comes up inside the tower, as
// to the gallery, and out from behind the tower's left wall at `balcony` [the owner, "Bakifrån runt tornet på
// balkongen"], 28.5 left of the tower's middle, where the last column of him is just clear of the wall (at 27.5 his
// brim's last column was over it, and showed the tick the way let him go). That is also the railing's left spot, so
// the floor and the railing reach left until his mug on the rail there stands over the railing's left post: 5
// further than the 38 they reached before the tea at the railing.
//
// His tea is taken standing at the railing (the design, 2026-11-12-teet-vid-racket-och-stjarnorna): a standing table at
// the floor's right end, from 9 to 20 right of the tower's middle, behind him and behind the railing [the owner: "Ok vi
// kör till höger", "ett bord som ser mer ut som detta ... alltså smal bas"]. A round top 11 wide in the keeper's indigo
// with a pale upper row, 10 over the floor, on a pole 1 wide with a foot; the railing's top and its post in `front`
// cross the pole, so the table reads as standing behind it. The pot stands at the top's near end, its spout toward him,
// clear of where the fish line meets the tower, as a plate of its own that is hidden while the pot is in his hand
// (`pour` frames 1 and 2), so that it is never in two places; its dark outline, lid and handle keep it from melting
// into the tower's white band behind it. He pours at `tea`, found from his front hand at the spout in `pour`
// frame 0 (routine.js), and leans at the railing there, at `balcony` and midway between.
//
// dx is right of the tower's middle, y up from the horizon.
// `out` is the middle of his feet at `balcony`; `wall` is the tower's left wall over the floor, where he goes out of
// sight behind it; `mug` how far his mug on the rail in `cup` reaches past his front hand; `posts` are the railing's
// posts right of its left end, which has one too. `door` is the seconds of the door edge from the ground to the
// balcony, room for the ways at both its ends and 0.5 s out of sight (routine.js, doorWay).
const BALCONY = {floor: 50, right: 20, out: -28.5, wall: -17, mug: 4, door: 4.5, posts: [-25, -12, 12, 19], rail: cozy.reach.teaRail};

// The floor's and the railing's left end: the column his mug on the rail reaches at `balcony`, facing left.
function balconyLeft() {
  const [hand] = cozy.manPoint("cup", 0, "front", false);
  return Math.floor(BALCONY.out - MAN.w / 2 + hand - BALCONY.mug);
}

// The standing table: its left end, its width, its top's height over the floor, and the pot's spout's column, on
// the top. The pot stands at the top's left end [the owner, 2026-11-13: A]; at its right end, under where the fish
// line meets the tower, it read as part of the line.
const TEA_TABLE = {left: 9, w: 11, top: cozy.reach.teaTable, pot: 0};

function balconyPlates(t) {
  const {R} = FYR;
  const F = BALCONY.floor, L = balconyLeft(), E = BALCONY.right;
  const anchor = (dx, y) => ({x: Math.round(R - dx), y: Math.round(y), fromRight: true});

  // The table, in the keeper's inks: 4 the key's indigo for the top, the pole and the foot, 5 the indigo paled for
  // the top's upper row. The plate runs from the top's upper row down to the row over the floor: the top 3 rows, the
  // round of it narrower by a pixel either end above and below its middle row, then the pole and its foot.
  const KEY = 4, PALE = 5, CREAM = 3;
  const TW = TEA_TABLE.w, TH = TEA_TABLE.top, mid = Math.floor(TW / 2);
  const table = t.plate("teaTable", "keep", TW, TH);
  table.box(1, 0, TW - 2, 1, PALE);
  table.box(0, 1, TW, 1, KEY);
  table.box(1, 2, TW - 2, 1, KEY);
  table.box(mid, 3, 1, TH - 5, KEY);
  table.box(mid - 2, TH - 2, 5, 1, KEY);
  table.box(mid - 3, TH - 1, 1, 1, KEY);
  table.box(mid + 3, TH - 1, 1, 1, KEY);

  // The pot, standing on the top, drawn by rows: a round body 3 wide in the cream with its right column in shade, the
  // spout at its left toward him rising to its tip, and the handle at its right, a ring round a pixel the tower shows
  // through. The lid, the foot, the handle and an outline round the body are in the dark key, so the pot reads
  // against the tower's white band behind it. 7 wide and 5 tall, its spout's tip at x 0.
  const POT_ROWS = [
    "..KKK..",
    "C.CCPKK",
    "KCCCPK.",
    ".KCCPKK",
    "..KKK..",
  ];
  const PW = POT_ROWS[0].length, PH = POT_ROWS.length;
  const pot = t.plate("teaPot", "keep", PW, PH);
  const potInk = {K: KEY, C: CREAM, P: PALE};
  POT_ROWS.forEach((row, y) => {
    for (let x = 0; x < PW; x++) if (potInk[row[x]]) pot.box(x, y, 1, 1, potInk[row[x]]);
  });
  const potLeft = TEA_TABLE.left + TEA_TABLE.pot;

  // The slab and its bracket, from the left wall out to a point inside the slab's left end; then the slab, shaded
  // toward its right end, and its underside in the frame's shade.
  const U = F - 3, deep = 10;
  const wall = -towerWidth((U - deep / 2) / FYR.D) / 2;
  const BW = E - L + 2, BH = 3 + deep + 2;
  const slab = t.plate("balcony", "top", BW, BH);
  const X = (dx) => dx - L, Y = (y) => F - y;
  const bracket = (dx, dy) => {
    const pts = [[X(wall) + dx, Y(U) + dy]];
    for (let k = 0; k <= 8; k++) {
      const a = (Math.PI / 2) * k / 8;
      pts.push([X(L + 1 + (wall - L - 1) * Math.sin(a)) + dx, Y(U - deep + deep * Math.cos(a)) + dy]);
    }
    pts.push([X(wall) + dx, Y(U - deep) + dy]);
    return pts;
  };
  slab.poly(bracket(1, 1), 6);
  slab.box(X(L) + 1, Y(F) + 1, E - L, 3, 6);
  slab.poly(bracket(0, 0), 1);
  slab.poly(bracket(0, 0), 5, shade(X(0), Y(U), X(0), Y(U - deep), 0.6));
  slab.box(X(L), Y(F), E - L, 3, 1);
  // Its top row, the floor's edge, in the edge's ink: the frame by day, lighter by night.
  slab.box(X(L), Y(F), E - L, 1, 8);
  slab.box(X(4), Y(F), E - 4, 3, 5, shade(X(4), 0, X(E), 0, 0.8));
  slab.box(X(L), Y(U) - 1, E - L, 1, 5);

  const rail = t.plate("balconyRail", "top", E - L, BALCONY.rail);
  for (const dx of [L, ...BALCONY.posts]) rail.box(X(dx), 0, 1, BALCONY.rail, 1);
  rail.box(0, 0, E - L, 1, 1);

  return {
    items: {
      balcony: {id: "balcony", plate: "balcony", anchor: anchor(L, F)},
      // The table's plate ends on the row over the floor; the pot stands on its top's upper row.
      table: {id: "teaTable", plate: "teaTable", anchor: anchor(TEA_TABLE.left, F + TH)},
      pot: {id: "teaPot", plate: "teaPot", anchor: anchor(potLeft, F + TH + PH), when: ["not-pouring"]},
      rail: {id: "balconyRail", plate: "balconyRail", anchor: anchor(L, F + BALCONY.rail)},
    },
    // Where he comes out, the wall he comes out from behind, the middle of the pot's spout's tip, the floor's row,
    // and the door edge's seconds.
    out: BALCONY.out, wall: BALCONY.wall, pot: [potLeft + 0.5, F + TH + PH - 1.5], row: F, door: BALCONY.door,
    // Where the rain lands hard on it: its floor, from end to end.
    floor: {from: [L, F], to: [E, F]},
  };
}
