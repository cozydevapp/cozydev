// The evening and the night: the window's pane lit warm from sunset until he sleeps, and the lights: the pane's,
// the palm lantern's (its lit paper is palm.js's), the alarm's own on the lanterns, and the sea-fire along the
// waterlines.

function drawNight(ctx) {
  const {t, patch} = ctx;
  const {Hu} = ctx.I;
  // The window's pane lit warm from sunset until he sleeps: the glass alone, under the frame's bar.
  const pane = patch("paneLit", "hut", HUT.x + WIN.x0, GROUND + WIN.y0, HUT.x + WIN.x1, GROUND + WIN.y1);
  {
    const c = offset(pane.c, HUT.x, GROUND);
    c.box(WIN.x0, WIN.y0, WIN.x1, WIN.y1, Hu.warm);
    c.box(WIN.x0 + 2, WIN.y0 + 2, WIN.x1 - 2, WIN.y1 - 3, Hu.warmCore);
    const mid = Math.round((WIN.x0 + WIN.x1) / 2 - 0.5);
    c.box(mid, WIN.y0, mid + 1, WIN.y1, Hu.frame);
  }

  // The sea-fire: faint blue lights along the spit's waterline and the near shore, three on each, in the strip right
  // of the text, each breathing in its own time.
  const fires = [];
  [[-30, 9, 0.22, 7.5, 0.1], [-118, 10, 0.22, 6.5, 0.8], [-204, 9, 0.2, 11, 0.65]].forEach(([x, radius, strength, seconds, late], q) => {
    t.place("fire" + q, {x: -x, y: Math.round(spitNear(x) - 3), fromRight: true});
    fires.push({at: "fire" + q, color: "#2ea8ff", radius, strength, breath: {seconds, depth: 0.7, late}, when: ["dark"]});
  });
  [[-40, 18, 0.24, 10.5, 0.4], [-110, 22, 0.28, 8, 0.9], [-176, 18, 0.24, 12, 0.15]].forEach(([x, radius, strength, seconds, late], q) => {
    t.place("glow" + q, {x: -x, y: Math.round(SHORE[0](x) + 2), fromRight: true});
    fires.push({at: "glow" + q, color: "#2ea8ff", radius, strength, breath: {seconds, depth: 0.7, late}, when: ["dark"]});
  });

  // The slow lights, at cadence 2: the pane's and the palm lantern's from sunset until he sleeps, as the lit pane
  // and the lit paper are, and the sea-fire in the dark.
  const glow = [
    {at: "pane", color: "#ffab4a", radius: 12, strength: 0.34, breath: {seconds: 13.5, depth: 0.3}, when: EVENING},
    // The lantern in the palm as the evening's light: a soft amber, not the alarm's.
    {at: "lamp", color: "#ffc070", radius: 15, strength: 0.14, breath: {seconds: 17, depth: 0.25, late: 0.4}, when: EVENING},
    ...fires,
  ];
  // The alarm's own, at cadence 1 with the lanterns they ride on, each on the flame in the ring's middle (lanterns.js:
  // the ring is each box's foot, column 8): on the one lit on the basket (only there before him, where the light is
  // due before he comes; before the lit step it is not in the alarm's light), on the one he lifts, on the one he holds
  // (riding its bob) and on each one let go, which falls with it as it grows small and far and is gone with it.
  const lit = {radius: 20, strength: 0.55};
  const lights = [
    Object.assign({on: "prep", x: 8, y: 22}, lit),
    Object.assign({on: "raise", x: 8, y: 22}, lit),
    Object.assign({on: "full", x: 8, y: 22}, lit),
    Object.assign({on: "risen", x: 8, y: 22, end: 0}, lit),
  ];
  return {paneLit: pane.item({when: EVENING}), glow, lights};
}
