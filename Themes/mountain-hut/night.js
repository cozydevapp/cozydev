// The night, as Deepwood's: what lights it comes from the hut. While he is up after sunset the window and the door's
// small pane are lit from inside, drawn warm (two plates of their own), and the engine's soft lights fall out of them
// onto the terrace and the snow under it. The window is the alarm's too: while the lantern is lit its own lamp
// takes over and the evening's warm window steps aside, so the alarm stays the strongest light. Only the snow
// lantern by the snowman burns all night, the candle in it; the hut is dark while he sleeps (R22).
//
// [place, x, y, colour, radius, strength, breath seconds, depth, late, when]: x and y are the light's middle from the
// right edge and over the horizon. The breaths are slow and of different lengths, so no two swell together.

function nightParts(t, ctx) {
  const {HUT} = ctx;
  const doorX = -(HUT.x + (DOOR.x0 + DOOR.x1) / 2);
  const winX = -(HUT.x + (WIN.x0 + WIN.x1) / 2), winY = HUT.floor + (WIN.y0 + WIN.y1) / 2;
  const evening = ["not-day", "not-asleep"];
  const LIGHTS = [
    // The window's warmth at the glass, and where it falls: the terrace under it and the snow below its edge.
    ["windowGlow", winX, winY, "#ffb860", 20, 0.3, 17.4, 0.25, 0.75, [...evening, "not-lit"]],
    ["windowSpill", winX - 4, HUT.floor - 6, "#ffb860", 36, 0.2, 17.4, 0.25, 0.75, [...evening, "not-lit"]],
    // The door's pane (the kit's door puts it 0.58 of the way up), and its warmth on the doorstep.
    ["pane", doorX, HUT.floor + Math.round(DOOR.top * 0.58) + 3, "#ffb860", 12, 0.3, 13.5, 0.3, 0, evening],
    ["paneSpill", doorX, HUT.floor - 6, "#ffb860", 28, 0.16, 13.5, 0.3, 0.1, evening],
    // The wall lantern's glass and the candle's flame on the tea table, lit as the window is: soft and near.
    ["doorLantern", -(HUT.x - 28.5), HUT.floor + 22, "#ffb860", 18, 0.24, 9.1, 0.2, 0.3, evening],
    ["tableCandle", -(HUT.x - 61.5), HUT.floor + 13, "#ffc070", 11, 0.2, 5.3, 0.3, 0.6, evening],
    // The lantern's opening (snowman.js, LANTERN: its plate stands from 172 to 161, the hole on its rows 4 and 5; the light's middle two points right of the hole's, on the cone, toward the snowman).
    ["snowLantern", 164, -22, "#ffa850", 26, 0.42, 7.3, 0.12, 0, ["not-day"]],
  ];
  // The lit glass: the window's four panes and the door's one, warm with a brighter core, under the hut's frame
  // and bars (main.js lays the window's between the glass and the hut, the door's over the hut).
  const G = inkSet(t, sky, "glow", [
    ["warm", () => [0.95, 0.62, 0.30]], ["core", () => [1.0, 0.80, 0.50]], ["dim", () => [0.70, 0.42, 0.24]],
  ]);
  const win = stand(t, "windowLit", "glow", WIN.x1 - WIN.x0, WIN.y1 - WIN.y0, -WIN.x0, WIN.y1);
  win.c.box(WIN.x0, WIN.y0, WIN.x1, WIN.y1, G.warm);
  win.c.box(WIN.x0 + 2, WIN.y0 + 2, WIN.x1 - 2, WIN.y1 - 2, G.core);
  win.c.box(WIN.x0, WIN.y0, WIN.x1, WIN.y0 + 2, G.dim);
  const pw = 8, px = Math.round((DOOR.x0 + DOOR.x1) / 2 - pw / 2), py = Math.round(DOOR.top * 0.58);
  const pane = stand(t, "paneLit", "glow", pw, 6, -px, py + 6);
  pane.c.box(px, py, px + pw, py + 6, G.warm);
  pane.c.box(px + 1, py + 1, px + pw - 1, py + 5, G.core);
  // The lantern's glass and the candle's flame, lit while the window is.
  const lamp = stand(t, "lampLit", "glow", 36, 16, 64, 25);
  lamp.c.box(-30, 20, -27, 24, G.warm);
  lamp.c.box(-29, 21, -28, 23, G.core);
  lamp.c.box(-62, 12, -61, 14, G.core);
  for (const [place, x, y] of LIGHTS) t.place(place, {x: Math.round(x), y: Math.round(y), fromRight: true});
  return {
    windowLit: win.item("windowLit", HUT.x, HUT.floor, {when: [...evening, "not-lit"]}),
    paneLit: pane.item("paneLit", HUT.x, HUT.floor, {when: evening}),
    lampLit: lamp.item("lampLit", HUT.x, HUT.floor, {when: evening}),
    lights: {fade: 4, lights: LIGHTS.map(
    ([at, , , color, radius, strength, seconds, depth, late, when]) => ({at, color, radius, strength, breath: {seconds, depth, late}, when}))}};
}
