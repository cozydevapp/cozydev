// The crystal: a night wood with a mossy stone low in the strip, stems rising out of the frame and crowns closing high
// up, drawn in tone. A fire burns beside the crystal, toward where the man stands: by default a hurricane lantern
// hanging from a stub branch of the stem right of the crystal, swinging a little, its flame flickering behind the glass
// and its light on the crystal's side, the stems and the floor under it (`cozy.value("fire")` also gives a campfire in
// a ring of stones at the stone's foot, and the ember on a shelf of the stone). Over the stone's crown a quartz druse
// grows with the day's work, turning slowly and sparking at its growing tip while the agents work. By day sunbeams
// fall slant through the crowns. When the agent asks the fire flames and its light climbs the stems beside it; when
// the question is urgent it burns red and beats once a second. Now and then
// small pale spirits of the wood come out from behind the stems and the stone on its left, look, climb, and go back.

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

  // The stack, bottom first (the plan's budget): places 2–7 are the sky's (Task 7), 14 the
  // moonlight (Task 7), 18 the frost (Task 6), 21 the new day (Task 5). The spirits come after the stone, which they
  // stand on, and leave out what the stone and the stem cover while they are behind them (spirits.js).
  drawAir(g, S);
  drawCanopy(g, S);
  drawFarStems(g, S);
  drawStems(g, S);
  drawVisit(g, S);
  drawNearStem(g, S);
  drawStone(g, S);
  drawSpirits(g, S);
  drawSunbeams(g, S);
  drawCore(g, S);
  drawCrystals(g, S);
  drawFlame(g, S);
  drawDust(g, S, ink);
  return g.doc();
}
