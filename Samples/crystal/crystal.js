// The crystal: a night wood with a mossy stone low in the strip, stems rising out of the frame and crowns closing high
// up, drawn in tone. A hurricane lantern hangs from a stub branch of the stem right of the crystal, over where the man
// stands, swinging a little, its flame flickering behind the glass and its light on the crystal's side, the stems and
// the floor under it. Over the stone's crown a quartz druse grows with the day's work, turning slowly and sparking at
// its growing tip while the agents work. High over the lantern the crowns open on a gap where the real moon crosses
// in its phase, its light falling in patches on the stone and the stems, and now and then a meteor; by day sunbeams
// fall slant through the crowns. When the agent asks the lantern blazes and its light climbs the stems beside it; when
// the question is urgent it burns red and beats once a second. Now and then small pale spirits of the wood come out
// from behind the stems and the stone on its left, look, climb, and go back.

function generate() {
  const g = cozy.glyphs({
    name: "crystal", title: "Crystal", author: "cozydev", version: "0.1.0", license: "MIT",
    canvas: { columns: COLS, rows: ROWS, anchor: "bottom", cell: [CW, CW], densities: [1], tone: TONE },
  });
  g.rim([[-10, 0.6], [0, 0.75], [15, 0.9]]);

  // Every ink before anything is drawn, so each density's file holds the same list.
  const ink = makeInks(g);
  makeGlow(g);
  const S = makeSurfaces(g, ink);

  // The stack, bottom first (the plan's budget). The sky, its stars, the moon and the meteors lie
  // before the crowns, which cut them round the gap. The frost lies on the stone and the stems' feet,
  // so it comes after them and after the moonlight, which would carry its needles' own cold and warm
  // tones into the stone's moonlit dots, and before the spirits, who walk over it, and the lantern's
  // light, which keeps it off the floor under it (wait.js). The moonlight is a lift on what lies
  // before it: the stems, the man and the stone, not the frost, the spirits, the lantern's light or
  // the crystal, which has its own `light` follow. The spirits come after the stone, which they stand on, and
  // leave out what the stone and the stem cover while they are behind them (spirits.js).
  g.sky(0.08);                                          // the gap shows a small part of the sky (C14)
  drawAir(g, S);
  drawSky(g, S);
  drawStars(g, S);
  drawMoon(g, S);
  drawMeteors(g, S);
  drawCanopy(g, S);
  drawFarStems(g, S);
  drawStems(g, S);
  drawVisit(g, S);
  drawNearStem(g, S);
  drawStone(g, S);
  drawMoonlight(g, S);
  drawFrost(g, S);
  drawFrostGlints(g, S);
  drawSpirits(g, S);
  drawSunbeams(g, S);
  drawCore(g, S);
  drawCrystals(g, S);
  drawGlints(g, S);
  drawFlame(g, S);
  drawDust(g, S, ink);
  drawNewDay(g, S);
  return g.doc();
}
