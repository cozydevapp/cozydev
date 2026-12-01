// The far island, the lagoon's bands, the near beach and what lies on it, the light on the water, and the two
// washes: the spit's and the near beach's.

function drawLagoon(ctx) {
  const {t, patch, book} = ctx;
  const {Is, Wa, Fo, Be} = ctx.I;
  // ---- the far island: two granite domes with palms in the saddle, and an islet; its foot thins out in a halftone ----
  const isle = patch("isle", "isle", -430, -1, -286, 36);
  {
    const c = isle.c;
    const footFade = cozy.screen(3, 45, 1, {x0: 0, y0: c.Y(5), x1: 0, y1: c.Y(0), to: 0});
    const hump = (x0, x1, h, skew, i) => {
      const top = [], n = 14;
      for (let k = 0; k <= n; k++) {
        const u = k / n, s = Math.pow(Math.sin(Math.PI * Math.pow(u, skew)), 0.8);
        top.push([x0 + (x1 - x0) * u, 5 + (h - 5) * s + (k % 3 === 1 ? 0.8 : 0)]);
      }
      c.poly([[x0, 5], ...top, [x1, 5]], i);
      c.box(x0, 0, x1, 5, i, footFade);
      return top;
    };
    // The islet furthest in, the palest.
    hump(-418, -396, 9, 1, Is.far);
    c.box(-409, 8, -408, 15, Is.far);
    c.ellipse(-408.5, 15, 4, 1.5, Is.far);
    c.box(-413, 12, -412, 15, Is.far);
    c.box(-405, 12, -404, 15, Is.far);
    // The island: its long back, the dome at its left and the lower one at its right, each with its right side in shade.
    hump(-376, -298, 10, 1, Is.lit);
    const a = hump(-374, -334, 27, 0.86, Is.lit);
    const sa = clipPolygon([[-374, 5], ...a, [-334, 5]], 0, -350, 1);
    if (sa.length >= 3) c.poly(sa, Is.shade);
    const b = hump(-330, -300, 17, 1.1, Is.lit);
    const sb = clipPolygon([[-330, 5], ...b, [-300, 5]], 0, -312, 1);
    if (sb.length >= 3) c.poly(sb, Is.shade);
    // Palms in the saddle and on the right dome's shoulder: a stem and a small star of fronds.
    for (const [x, y, h] of [[-334, 11, 9], [-327, 12, 11], [-341, 13, 7], [-304, 12, 8]]) {
      c.box(x, y, x + 1, y + h, Is.palm);
      c.ellipse(x + 0.5, y + h, 4, 1.5, Is.palm);
      c.box(x - 4, y + h - 3, x - 3, y + h, Is.palm);
      c.box(x + 4, y + h - 3, x + 5, y + h, Is.palm);
      c.box(x, y + h + 1, x + 1, y + h + 2, Is.palm);
    }
  }

  // ---- the lagoon and the near beach: bands between wandering lines, each ending in a fringe at the land's edge ----
  const X0 = -480, STEP = 16;
  const band = (c, top, under, i, floor) => {
    const up = [], low = [];
    for (let x = X0; x <= 0; x += STEP) {
      up.push([x, top(x)]);
      low.push([x, under ? Math.min(top(x) - 1, under(x) - 3) : floor]);
    }
    fadePoly(c, [...up, ...low.reverse()], i, EDGE);
  };
  // The lagoon's lines, from the spit to the near shore; left of the spit's tip its first line falls away, so the
  // water's own edge toward the sea is slanted there.
  const LAG = [
    wavy(-7, 0.5, 60, 301, 0, (x) => 0.34 * Math.max(0, TIP + 2 - x)),
    wavy(-42, 2.4, 44, 302, 0.02),
    wavy(-61, 3.2, 56, 303, 0.08),
    wavy(-86, 3.6, 60, 304, 0.2),
    wavy(-104, 2.6, 48, 305, 0.27),
  ];
  const lagoon = sheet(t, "lagoon", "water", 0, 300);
  {
    const c = lagoon.c;
    LAG.forEach((f, q) => band(c, f, q + 1 < LAG.length ? LAG[q + 1] : SHORE[0], Wa["w" + q], -300));
  }
  const beach = sheet(t, "beach", "beach", -100, 250);
  {
    const c = beach.c;
    // Dry sand from the water's edge down: the first band, once a darker wet rim, is drawn in the dry sand's ink
    // [the owner, the stop of pass 2: "bara strand"].
    SHORE.forEach((f, q) => band(c, f, q + 1 < SHORE.length ? SHORE[q + 1] : null, Be["m" + Math.max(1, q)], -350));
  }
  // What shows in the water: the light on its ripples, shoals of pale sand, seagrass in the channel, and the mirror
  // of the boulders and the hut's stilts under the spit.
  const ripples = pager(t, "ripple", "water", -420, 0, -210, -10);
  {
    const r = rng(77);
    // Seagrass: dark flat patches in the channel, each with a darker heart.
    for (const [x, y, rx, ry] of [[-52, -70, 22, 4], [-118, -74, 30, 5.5], [-196, -82, 24, 4.5], [-18, -78, 12, 3], [-262, -98, 18, 4], [-160, -66, 12, 2.5]]) {
      if (!inside(x - rx, y, 20)) continue;
      ripples.ellipse(x, y, rx, ry, Wa.grass0);
      ripples.ellipse(x + rx * 0.15, y - ry * 0.2, rx * 0.6, ry * 0.5, Wa.grass1);
      ripples.ellipse(x - rx * 0.7, y + ry * 0.9, rx * 0.3, ry * 0.35, Wa.grass0);
    }
    // Shoals: pale lenses where the sand comes near the surface.
    for (const [x, y, rx, ry] of [[-150, -47, 26, 2.2], [-44, -52, 18, 1.8], [-84, -98, 30, 3], [-212, -124, 34, 3.4], [-232, -52, 16, 1.6]]) {
      if (inside(x - rx, y, 16)) ripples.ellipse(x, y, rx, ry, Wa.shoal);
    }
    // The mirror of the boulders at the tip, and of the hut's stilts: short dark dashes that thin out downward.
    for (const [x0, x1, y0, rows, i] of [[-242, -192, -22, 6, Wa.mirror], [-86, -12, -34, 4, Wa.mirrorSoft]]) {
      for (let row = 0; row < rows; row++) {
        let x = x0 + 6 * r();
        while (x < x1) {
          const len = 3 + 9 * r() * (1 - row / rows);
          const y = Math.round(spitNear(x) - 3 - row * 1.6);
          if (y < spitNear(x) - 2) ripples.box(Math.round(x), y, Math.round(x + len), y + 1, i);
          x += len + 3 + 10 * r() * (0.4 + row / rows);
        }
      }
    }
    // The light on the ripples: level dashes, short and few far off, long near the eye.
    for (let q = 0; q < 150; q++) {
      const x = -400 + 398 * r(), y = -36 - 150 * Math.pow(r(), 0.9);
      const near = Math.min(1, (-y - 30) / 120);
      const len = 3 + (4 + 12 * near) * r();
      if (!inside(x - 2, y, 30) || y < SHORE[0](x) + 5 || y > spitNear(x) - 6) continue;
      ripples.box(Math.round(x), Math.round(y), Math.round(x + len), Math.round(y) + 1, y < -96 ? Wa.lightNear : Wa.light);
      if (near > 0.5 && q % 3 === 0) ripples.box(Math.round(x + 2), Math.round(y) - 1, Math.round(x + len * 0.7), Math.round(y), y < -96 ? Wa.lightNear : Wa.light);
    }
  }

  // ---- what lies on the near beach, the largest lowest: driftwood, a fallen frond, a creeper in flower, husks ----
  const litter = pager(t, "litter", "beach", -400, 0, -350, -110);
  {
    const c = litter, r = rng(53);
    const shoreAt = SHORE[1];
    // Lenses of light on the sand's swells and dents in their lee, so that no band lies bare.
    for (let q = 0; q < 46; q++) {
      const x = -380 + 378 * r(), y = shoreAt(x) - 8 - 200 * Math.pow(r(), 1.3);
      if (!inside(x - 16, y, 30) || y < -340) continue;
      const big = 0.5 + Math.min(1, (shoreAt(x) - y) / 120);
      if (q % 3 === 0) c.ellipse(x, y, (8 + 10 * r()) * big, 1 + 0.8 * big, Be.lit);
      else c.box(Math.round(x), Math.round(y), Math.round(x + 2 + 5 * big * r()), Math.round(y) + 1, q % 3 === 1 ? Be.dent : Be.dentDeep);
    }
    // A starfish near the water and a conch above the tide line.
    const star = (x, y, s) => {
      const pts = [];
      for (let k = 0; k < 10; k++) {
        const a = Math.PI * (0.5 + k / 5), rr = k % 2 ? s * 0.42 : s;
        pts.push([x + rr * Math.cos(a), y + rr * 0.8 * Math.sin(a)]);
      }
      c.poly(shift(pts, 1, -1), Be.key);
      c.poly(pts, Be.star);
      c.ellipse(x - 0.5, y + 0.5, s * 0.3, s * 0.25, Be.starLit);
    };
    star(-58, shoreAt(-58) - 4, 5.5);
    const conch = (x, y) => {
      c.poly([[x - 7, y + 1], [x - 2, y + 6], [x + 4, y + 6.5], [x + 8, y + 3], [x + 6, y], [x - 3, y - 0.5]], Be.key);
      c.poly([[x - 8, y + 2], [x - 3, y + 7], [x + 3, y + 7.5], [x + 7, y + 4], [x + 5, y + 1], [x - 4, y + 0.5]], Be.conch);
      c.poly([[x - 1, y + 1], [x + 5, y + 1.5], [x + 6, y + 3.5], [x + 1, y + 4]], Be.conchPink);
      c.box(x - 5, y + 3, x - 4, y + 5, Be.conchShade);
      c.box(x - 2, y + 4, x - 1, y + 7, Be.conchShade);
      c.box(x + 1, y + 5, x + 2, y + 7, Be.conchShade);
    };
    conch(-22, -146);
    // Husks of coconut, one split.
    const husk = (x, y, s) => {
      c.ellipse(x + 1, y - 1, s, s * 0.78, Be.key);
      c.ellipse(x, y, s, s * 0.8, Be.husk);
      c.ellipse(x + s * 0.3, y - s * 0.2, s * 0.6, s * 0.5, Be.huskDark);
      c.ellipse(x - s * 0.3, y + s * 0.3, s * 0.45, s * 0.3, Be.huskLit);
    };
    husk(-88, -170, 5.5);
    husk(-76, -175, 4.5);
    husk(-232, -252, 7);
    // Driftwood: a bleached trunk lying along the shore, a stub of a branch standing from it, its sawn end to the left.
    const log = (x0, x1, y, rr) => {
      c.ellipse((x0 + x1) / 2 + 3, y - 1, (x1 - x0) / 2 + 2, 2.2, Be.dentDeep);
      c.poly(shift([[x0, y], [x1 - 6, y], [x1, y + rr * 0.8], [x1 - 5, y + 2 * rr], [x0, y + 2 * rr]], 1, -1), Be.key);
      c.poly([[x0, y], [x1 - 6, y], [x1, y + rr * 0.8], [x1 - 5, y + 2 * rr], [x0, y + 2 * rr]], Be.wood);
      c.poly([[x0, y + rr * 1.3], [x1 - 4, y + rr * 1.3], [x1 - 5, y + 2 * rr], [x0, y + 2 * rr]], Be.woodLit);
      c.poly([[x0, y], [x1 - 6, y], [x1 - 2, y + rr * 0.6], [x0, y + rr * 0.6]], Be.woodShade);
      for (let x = x0 + 8; x < x1 - 10; x += 9 + Math.round(8 * r())) c.box(x, y + rr * 0.6, x + 4 + Math.round(5 * r()), y + rr * 0.6 + 1, Be.woodShade);
      c.ellipse(x0, y + rr, rr * 0.5, rr, Be.woodEnd);
      c.ellipse(x0, y + rr, rr * 0.22, rr * 0.5, Be.woodShade);
      const bx = x0 + (x1 - x0) * 0.62;
      c.poly([[bx, y + 2 * rr - 1], [bx + 4, y + 2 * rr - 1], [bx + 11, y + 2 * rr + 9], [bx + 8, y + 2 * rr + 10]], Be.wood);
      c.poly([[bx, y + 2 * rr - 1], [bx + 1.5, y + 2 * rr - 1], [bx + 9, y + 2 * rr + 10], [bx + 8, y + 2 * rr + 10]], Be.woodLit);
    };
    log(-176, -100, -196, 4.5);
    log(-330, -236, -306, 6);
    // A fallen frond, dry at its tip: a rib with leaflets to both sides, lying on the sand.
    const lying = (x, y, o) => {
      const body = frondPieces(o, 1), top = frondPieces(o, 0.5);
      body.forEach((pts) => c.poly(shift(pts, x + 1, y - 1), Be.key));
      body.forEach((pts, j) => c.poly(shift(pts, x, y), j < 3 ? Be.frondDark : Be.frondDry));
      top.forEach((pts, j) => c.poly(shift(pts, x, y), j < 2 ? Be.frond : Be.frondDry));
    };
    lying(-10, -187, {a: 186, len: 62, droop: 0.06, L: 9, up: 0.9, hang: 0.1});
    lying(-196, -262, {a: 8, len: 84, droop: -0.05, L: 12, up: 0.9, hang: 0.1});
    // The creeper: runners over the sand from the window's corner, heart leaves in pairs and pink trumpets.
    const runner = (x0, x1, f) => {
      runs(c, Math.min(x0, x1), Math.max(x0, x1), f, 1, Be.vineDark);
      const n = Math.max(2, Math.round(Math.abs(x1 - x0) / 9));
      for (let q = 0; q <= n; q++) {
        const x = x0 + (x1 - x0) * q / n, y = f(x), s = 2.6 + 1.4 * r();
        c.ellipse(x - 1, y + s * 0.8, s, s * 0.7, q % 3 === 0 ? Be.vineLit : Be.vine);
        c.ellipse(x + 2, y - s * 0.5, s * 0.9, s * 0.6, q % 2 ? Be.vine : Be.vineDark);
        if (q % 3 === 1) {
          c.box(Math.round(x) - 2, Math.round(y) + 2, Math.round(x) + 2, Math.round(y) + 5, Be.bloom);
          c.box(Math.round(x) - 3, Math.round(y) + 3, Math.round(x) + 3, Math.round(y) + 4, Be.bloom);
          c.box(Math.round(x) - 1, Math.round(y) + 3, Math.round(x) + 1, Math.round(y) + 4, Be.bloomHeart);
        }
      }
    };
    runner(-2, -74, (x) => -172 + 0.1 * x + 3 * Math.sin(x / 11));
    runner(-2, -50, (x) => -158 + 0.16 * x + 2 * Math.sin(x / 8 + 1));
    runner(-2, -128, (x) => -228 + 0.05 * x + 5 * Math.sin(x / 17 + 2));
    runner(-20, -96, (x) => -246 - 0.12 * x + 4 * Math.sin(x / 13));
    runner(-2, -160, (x) => -292 + 0.04 * x + 6 * Math.sin(x / 21 + 1));
    runner(-60, -150, (x) => -316 - 0.06 * x + 4 * Math.sin(x / 12 + 3));
  }

  // ---- the wash: tongues of foam that slide up the sand and back, each in its own time ----
  // A slow swash [the owner, the stop of pass 2: "B, mjuk"]: a tongue's front rolls up and back on whole pixels, a few
  // columns a drawing and never the whole front on one, up a little faster than it drains, its middle leading its
  // ends; the spit's in 64 drawings, the book's most, at the layer's 6 a second (10.7 s). Over the columns from
  // x - half to x + half the sheet stands from the shore line to its front, and a rim of foam on the front's row.
  const tongue = (c, shore, x, half, d, bulge, I) => {
    const x0 = Math.round(x - half), x1 = Math.round(x + half);
    const up = (xx) => {
      const f = 2 * (xx - x0) / (x1 - x0) - 1;
      return Math.round(shore(xx) + d + bulge * (1 - f * f));
    };
    // In pieces of at most 14 columns, since a stepped outline takes up to four points a column and a polygon 64.
    for (let q = x0; q < x1; q += 14) {
      const z = Math.min(x1, q + 14);
      clothBand(c, q, z, up, (xx) => Math.round(shore(xx) - 1.5), I.sheet);
      clothBand(c, q, z, up, (xx) => up(xx) - 1, I.foam);
    }
  };
  const WASH = [[-26, 20, 0.0], [-66, 16, 0.4], [-104, 22, 0.15], [-144, 17, 0.62], [-180, 14, 0.3]];
  const NEAR = [[-34, 30, 0.1], [-96, 34, 0.55], [-158, 30, 0.3], [-222, 34, 0.8], [-282, 30, 0.45]];
  // The near beach's in 56 (9.3 s), so the two do not loop in one length side by side (check M5).
  const WN = 64, NN = 56;
  const drawWash = (c, shore, list, n, k, base, amp, bulge, I, skip) => {
    for (const [x, half, ph] of list) {
      if (skip && skip(x, half)) continue;
      const w = 0.5 + 0.5 * Math.sin(2 * Math.PI * (k / n + ph));
      tongue(c, shore, x, half, base - amp + 2 * amp * Math.pow(w, 1.3), bulge, I);
    }
  };
  const wash = book("wash", "foam", -262, -40, 0, -4, WN, (k, c) => {
    drawWash(c, spitNear, WASH, WN, k, 1.1, 1.1, 1.2, {foam: Fo.foam, sheet: Fo.sheet});
  }, {fps: 6});
  const washNear = book("washNear", "foam", -330, -230, 0, -100, NN, (k, c) => {
    drawWash(c, SHORE[0], NEAR, NN, k, 1.5, 1.6, 2.2, {foam: Fo.foamNear, sheet: Fo.sheetNear},
      (x, half) => !inside(x - half, SHORE[0](x - half), 10));
  }, {fps: 6});

  return {
    back: [isle.item(), lagoon.item, beach.item, ...ripples.items, ...litter.items],
    sway: [wash, washNear],
  };
}
