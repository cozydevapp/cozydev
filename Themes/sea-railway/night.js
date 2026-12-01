// The evening, after Deepwood's night (Themes/deepwood/night.js): from sunset until he sleeps the lower window and the
// door's pane are lit, the engine's soft lights lie over them and on the grass before them, and the window's mirror
// lies in the still water as short runs of its amber. While he sleeps the house is dark: nothing of this is drawn.

// When the house is lit: from the sun's setting (not only once the night is dark, so the dusk's train never passes a
// dark house), until he sleeps.
const HOME_LIT = ["not-day", "not-asleep"];

// The door's pane, in the house's coordinates: where door() draws it for the door from x 7 to 27 and y 3 to 29.
const DOOR_PANE = {x0: 14, x1: 21, y0: 18, y1: 24};

// The engine's soft lights: [place, x, y, colour, radius, strength, breath seconds, depth, late]. x and y are the
// place's point from the right edge and over the horizon. They stay well under the lantern's (check L1), and the pane
// under the lit glass, so the lantern is the strongest light when it is lit (R13).
const HOME_LIGHTS = [
  ["pane", -(HX + (PANE.x0 + PANE.x1) / 2), G + (PANE.y0 + PANE.y1) / 2, "#ff9a40", 10, 0.08, 13.5, 0.3, 0],
  ["doorPane", -(HX + (DOOR_PANE.x0 + DOOR_PANE.x1) / 2), G + (DOOR_PANE.y0 + DOOR_PANE.y1) / 2, "#ff9a40", 7, 0.08, 13.5, 0.3, 0],
  // On the grass before the window and before the door's step: low and wide, the light that falls out of the house.
  ["paneGrass", -(HX + (PANE.x0 + PANE.x1) / 2), G - 6, "#ff9a40", 14, 0.16, 13.5, 0.3, 0.1],
  ["doorGrass", -(HX + (DOOR_PANE.x0 + DOOR_PANE.x1) / 2), G - 5, "#ff9a40", 11, 0.12, 13.5, 0.3, 0.1],
];

function drawNight(ctx) {
  const {area, P, t} = ctx, C = P.house, W = P.water;

  // The lit window: amber glass in a darker rim, its cross of bars.
  const lit = area("paneLit", "house", HX + PANE.x0, G + PANE.y0, HX + PANE.x1, G + PANE.y1), lc = offset(lit.c, HX, G);
  lc.box(PANE.x0, PANE.y0, PANE.x1, PANE.y1, C.warmRim);
  lc.box(PANE.x0 + 1, PANE.y0 + 1, PANE.x1 - 1, PANE.y1 - 1, C.warm);
  lc.box(PANE.x0 + 5, PANE.y0, PANE.x0 + 6, PANE.y1, C.warmBar);
  lc.box(PANE.x0, PANE.y0 + 6, PANE.x1, PANE.y0 + 7, C.warmBar);

  // The door's pane, lit the same.
  const D = DOOR_PANE;
  const door = area("doorLit", "house", HX + D.x0, G + D.y0, HX + D.x1, G + D.y1), dc = offset(door.c, HX, G);
  dc.box(D.x0, D.y0, D.x1, D.y1, C.warmRim);
  dc.box(D.x0 + 1, D.y0 + 1, D.x1 - 1, D.y1 - 1, C.warm);

  // The window's mirror under the shore: runs of its amber on the wall's mirror rows, shorter and fewer further
  // down, a little wider than the window as a mirror on still water is.
  const M = {x0: HX + PANE.x0, x1: HX + PANE.x1 + 1, top: -31, bottom: -45};
  const mirror = area("paneMirror", "water", M.x0, M.bottom, M.x1, M.top + 1), mc = mirror.c, r = rng(1414);
  for (let y = M.top; y >= M.bottom; y -= 2) {
    const depth = (M.top - y) / (M.top - M.bottom);
    for (let x = M.x0 + Math.round(3 * r()); x < M.x1 - 1; ) {
      const L = Math.max(2, Math.round((4 - 1.5 * depth) * (0.6 + 0.8 * r())));
      if (r() < 0.75 - 0.4 * depth) mc.box(x, y, Math.min(M.x1, x + L), y + 1, depth < 0.4 ? W.mPane : W.mPaneDim);
      x += L + 2 + Math.round(3 * depth * r());
    }
  }

  for (const [place, x, y] of HOME_LIGHTS) t.place(place, {x: Math.round(x), y: Math.round(y), fromRight: true});
  return {
    items: [lit.item({when: HOME_LIT}), door.item({when: HOME_LIT}), mirror.item({when: HOME_LIT})],
    lights: HOME_LIGHTS.map(([at, , , color, radius, strength, seconds, depth, late]) =>
      ({at, color, radius, strength, breath: {seconds, depth, late}, when: HOME_LIT})),
  };
}
