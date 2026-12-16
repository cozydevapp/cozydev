// A board that shows every signal a glyph theme can read, each by itself: made for the tests and the studio, not to
// live behind the text. It is a test piece and no theme.
//
// Six lanterns stand in two rows of three, one a state: the question (amber dots), its urgency (red squares beating
// once a second), a finish (white rings), a failed turn (a red cross), a session resting against the usage limit (blue
// bars) and a session quiet for a while (dim green dashes, steady, since a quiet is no fault). Under the limit's
// lantern a reset that is known is counted in quarter hours; one nobody knows is a still dashed line that counts
// nothing. Below them the plan: a slot a step, up to twelve, lit as they are done, and a bar of the share done. Then
// the sessions: a ring each, up to seven, those asking filled amber; under them a row each for those failed (red
// crosses), those at work (green dashes) and those whose turn is over (white squares, a failed one too). Lowest, a
// violet mark a background task. A turn interrupted flashes along the lanterns' top, a step done round the plan, and a
// session that goes on after the limit round the limit's lantern; each flash is gone within a second.
//
// Units: the canvas is 128 columns by 200 rows of 3 pt, anchored at the top. Everything is drawn in the strip right of
// the text (its 80 right columns, 240 pt); the 48 left of it hold only the calm sky.

const COLUMNS = 128, ROWS = 200, OFF = 48;  // OFF: the canvas's columns left of the strip

// The lanterns: the columns their boxes are centred on, the rows their boxes start at, and their side in cells.
const LAMP_COLUMNS = [64, 88, 112], LAMP_ROWS = [12, 34], LAMP = 14;
// The plan's row: twelve slots of five cells, a cell apart, from column 52; the bar under it in 24 parts of 3.
const PLAN_ROW = 64, SLOT = 6, PLAN_FROM = 52, BAR_ROW = 72, BAR_PARTS = 24;
// The sessions' rows: seven slots of six cells, four apart, from column 54, the rows of the kinds under them, and the
// background's row lowest.
const SESSION_ROW = 90, FAILED_ROW = 97, WORK_ROW = 101, DONE_ROW = 104, SESSION_SLOT = 10, SESSION_FROM = 54,
  SESSION_SIDE = 6, BACKGROUND_ROW = 110;

function generate() {
  const g = cozy.glyphs({
    name: "signals", title: "Signals", author: "cozydev", version: "0.1.0", license: "MIT",
    canvas: { columns: COLUMNS, rows: ROWS, anchor: "top" },
  });
  g.rim([[-10, 0], [0, 0.6], [15, 0.9]]);
  g.stops([
    { elevation: -12, side: "both", light: "#5a6a9a" }, { elevation: -4, side: "both", light: "#c08a70" },
    { elevation: 12, side: "both", light: "#ffffff" },
  ]);
  g.ink(["#0a0d16", "#2a2230", "#7fa6c8"]);  // ink 0, what lies under everything
  const sky = g.ink(["#141a2c", "#4a3a4a", "#9cc0dc"]);
  // The housings and the unlit slots: darker than the sky by day too, so the board at rest is quiet.
  const housing = g.ink(["#2a3246", "#3a3240", "#5a7088"]), unlit = g.ink(["#1e2436", "#2e2838", "#6a86a0"]);
  const amber = g.ink("#ff9a2a"), red = g.ink("#ff3a2a"), white = g.ink("#f4f1ea"), crimson = g.ink("#d8283c");
  const cross = g.ink("#ff8a96"), blue = g.ink("#5a8cff"), pale = g.ink("#b8d0ff"), moss = g.ink("#7a9a70");
  const green = g.ink("#70c070"), gold = g.ink("#c8e070"), violet = g.ink("#a080e0"), warm = g.ink("#ffa040");
  const ring = g.ink("#8a96a8");

  g.glow({ near: { reach: 12, gain: 1.5 }, haze: 0.05 });

  // 1: the sky, a tone from the top, under the text as over the board.
  g.tone({ name: "sky", from: "top", length: 60, ramp: [{ at: 0, ink: sky, mark: "dot", size: 0.2 }] });

  // The box of lantern n (0 to 5, by rows): its first column and row.
  const box = (n) => ({ column: LAMP_COLUMNS[n % 3] - LAMP / 2, row: LAMP_ROWS[Math.floor(n / 3)] });
  // Each cell inside a lantern's housing, a cell in from its edge: draw(i, j, u, v) with u and v from 0 to INNER - 1.
  const INNER = LAMP - 2;
  const inside = (n, draw) => {
    const b = box(n);
    for (let v = 0; v < INNER; v++) for (let u = 0; u < INNER; u++) draw(b.column + 1 + u, b.row + 1 + v, u, v);
  };

  // 2: the housings, always there: a ring of small squares round each lantern, so six places stand even at rest.
  g.still("housings", (f) => {
    for (let n = 0; n < 6; n++) {
      const b = box(n);
      for (let k = 0; k < LAMP; k++) {
        for (const [i, j] of [[b.column + k, b.row], [b.column + k, b.row + LAMP - 1], [b.column, b.row + k],
          [b.column + LAMP - 1, b.row + k]]) f.put(i, j, { mark: "square", size: 0.45, ink: housing });
      }
    }
  });

  // 3 to 8: the lanterns, each lit by its own word, in its own colour and its own mark, so each is told from its
  // neighbours by where it stands, its colour and its texture at once.
  g.still("lamp-asking", (f) => inside(0, (i, j) => f.put(i, j, { mark: "dot", size: 0.85, ink: amber, ground: 2 / 7, emit: true })))
    .when("asking").emits({ strength: 0.45, reach: "near" });
  // The urgency beats once a second and keeps a floor, so a still picture of it is never dark.
  g.loop("lamp-urgent", { seconds: 1, every: 3 }, (f, k, t) => {
    const beat = 0.5 + 0.5 * Math.cos(2 * Math.PI * t);
    inside(1, (i, j) => f.put(i, j, { mark: "square", size: 0.55 + 0.4 * beat, ink: red, ground: (2 + Math.round(2 * beat)) / 7, emit: true }));
  }).when("urgent").emits({ strength: 0.9, reach: "near" });
  // A finish is white; a failed turn is a finish too, so the white one keeps out of it and the two are two pictures.
  g.still("lamp-done", (f) => inside(2, (i, j) => f.put(i, j, { mark: "ring", size: 0.8, ink: white, ground: 1 / 7, emit: true })))
    .when("done", "!failed").emits({ strength: 0.4, reach: "near" });
  g.still("lamp-failed", (f) => inside(3, (i, j, u, v) => {
    const onCross = u === v || u === INNER - 1 - v;
    f.put(i, j, onCross
      ? { mark: "square", size: 0.95, ink: cross, ground: 5 / 7, emit: true }
      : { mark: "dot", size: 0.35, ink: crimson, ground: 3 / 7, emit: true });
  })).when("failed").emits({ strength: 0.7, reach: "near" });
  // The limit: rows of flat bars, a gate shut.
  g.still("lamp-limited", (f) => inside(4, (i, j, u, v) => f.put(i, j, v % 2 === 0
    ? { mark: "long", size: 1, ink: blue, ground: 3 / 7, emit: true }
    : { mark: "dot", size: 0.2, ink: blue, ground: 2 / 7, emit: true })))
    .when("limited").emits({ strength: 0.6, reach: "near" });
  // A quiet session: dim and steady, no glow, so it never reads as a fault.
  g.still("lamp-stalled", (f) => inside(5, (i, j, u, v) => f.put(i, j, (u + v) % 2 === 0
    ? { mark: "dash", size: 0.8, ink: moss, ground: 2 / 7 }
    : { mark: "dot", size: 0.2, ink: moss, ground: 2 / 7 })))
    .when("stalled");

  // 9 and 10: the reset under the limit's lantern. One that is known is counted: a standing bar for each quarter hour
  // left, up to twelve (three hours); one nobody knows is a still dashed line lying where the bars would stand, never a
  // count of time.
  const resetRow = LAMP_ROWS[1] + LAMP + 2, resetFrom = LAMP_COLUMNS[1] - 12;
  g.parts("reset-known", 12, (f, i) => {
    f.put(resetFrom + 2 * i, resetRow, { mark: "bar", size: 0.9, ink: pale, ground: 2 / 7, emit: true });
  }).when("limited", "in:reset:0:10079").emits({ strength: 0.6, reach: "near" })
    .follows({ what: "count", of: "reset", line: [[0, 0], [180, 12]] });
  g.still("reset-unknown", (f) => {
    for (let i = 0; i < 12; i++) f.put(resetFrom + 2 * i, resetRow, { mark: "long", size: 0.8, ink: ring });
  }).when("limited", "in:reset:10080:10080");

  // 11 to 14: the plan, only while there is one. A dim track under the bar, a slot for each step, the steps done lit,
  // and the bar of the share done, worked out from the true counts.
  const slot = (i) => PLAN_FROM + SLOT * i;
  g.still("plan-track", (f) => {
    for (let i = PLAN_FROM; i < PLAN_FROM + 3 * BAR_PARTS; i++) f.put(i, BAR_ROW, { mark: "dot", size: 0.3, ink: unlit });
  }).when("planned");
  g.parts("plan-steps", 12, (f, i) => {
    for (let v = 0; v < 4; v++) for (let u = 0; u < 5; u++) {
      const edge = u === 0 || u === 4 || v === 0 || v === 3;
      if (edge) f.put(slot(i) + u, PLAN_ROW + v, { mark: "square", size: 0.4, ink: ring });
    }
  }).count("steps");
  g.parts("plan-done", 12, (f, i) => {
    for (let v = 1; v < 3; v++) for (let u = 1; u < 4; u++) {
      f.put(slot(i) + u, PLAN_ROW + v, { mark: "square", size: 0.9, ink: gold, ground: 3 / 7, emit: true });
    }
  }).count("stepsDone").emits({ strength: 0.8, reach: "near" });
  g.parts("plan-bar", BAR_PARTS, (f, i) => {
    for (let u = 0; u < 3; u++) f.put(PLAN_FROM + 3 * i + u, BAR_ROW, { mark: "square", size: 0.7, ink: gold, ground: 2 / 7 });
  }).when("planned").follows({ what: "count", of: "progress", line: [[0, 0], [1, BAR_PARTS]] });

  // 15 to 20: the sessions, every kind counted from the left under the same slots, so a kind never stands under a
  // slot no session has. A ring each session, those asking filled amber inside their rings; under the rings a row of
  // red crosses for those whose turn failed, a row of green dashes for those at work and a row of white squares for
  // those whose turn is over, a failed one too.
  const sessionAt = (i) => SESSION_FROM + SESSION_SLOT * i;
  g.parts("sessions", 7, (f, i) => {
    for (let v = 0; v < SESSION_SIDE; v++) for (let u = 0; u < SESSION_SIDE; u++) {
      const edge = u === 0 || u === SESSION_SIDE - 1 || v === 0 || v === SESSION_SIDE - 1;
      if (edge) f.put(sessionAt(i) + u, SESSION_ROW + v, { mark: "dot", size: 0.5, ink: ring });
    }
  }).count("sessions");
  g.parts("sessions-asking", 7, (f, i) => {
    for (let v = 1; v < SESSION_SIDE - 1; v++) for (let u = 1; u < SESSION_SIDE - 1; u++) {
      f.put(sessionAt(i) + u, SESSION_ROW + v, { mark: "dot", size: 0.9, ink: amber, ground: 3 / 7, emit: true });
    }
  }).count("sessionsAsking").emits({ strength: 0.6, reach: "near" });
  g.parts("sessions-failed", 7, (f, i) => {
    for (const [u, v] of [[0, 0], [2, 0], [1, 1], [0, 2], [2, 2]]) {
      f.put(sessionAt(i) + 2 + u, FAILED_ROW + v, { mark: "square", size: 0.9, ink: cross, ground: 3 / 7, emit: true });
    }
  }).count("sessionsFailed").emits({ strength: 0.6, reach: "near" });
  g.parts("sessions-working", 7, (f, i) => {
    for (let u = 1; u < SESSION_SIDE - 1; u++) f.put(sessionAt(i) + u, WORK_ROW, { mark: "dash", size: 0.9, ink: green, ground: 2 / 7 });
  }).count("sessionsWorking");
  g.parts("sessions-done", 7, (f, i) => {
    for (let u = 1; u < SESSION_SIDE - 1; u++) f.put(sessionAt(i) + u, DONE_ROW, { mark: "square", size: 0.7, ink: white, ground: 2 / 7 });
  }).count("sessionsDone");

  // 21: a mark a background task.
  g.parts("background", 7, (f, i) => {
    f.put(SESSION_FROM + 1 + 4 * i, BACKGROUND_ROW, { mark: "dot", size: 0.9, ink: violet, ground: 2 / 7, emit: true });
  }).count("background").emits({ strength: 0.8, reach: "near" });

  // 22 to 24: the flashes, each played once on its event and gone within a second: a line of warm light along the
  // lanterns' top when a turn is interrupted, a frame of light round the plan when a step is done, and a ring
  // widening round the limit's lantern when a session goes on after it.
  const FLASH = 0.75;
  const fading = (t) => Math.max(0, 1 - t / FLASH);
  g.clip("flash-interrupted", { seconds: FLASH, every: 2 }, (f, k, t) => {
    const s = 0.8 * fading(t);
    if (s <= 0) return;
    for (let i = OFF + 6; i < COLUMNS - 4; i++) f.light(i, LAMP_ROWS[0] - 3, { ink: warm, strength: s, glow: "near" });
  }).on("interrupted");
  g.clip("flash-step", { seconds: FLASH, every: 2 }, (f, k, t) => {
    const s = 0.7 * fading(t);
    if (s <= 0) return;
    const top = PLAN_ROW - 2, bottom = BAR_ROW + 2, left = PLAN_FROM - 2, right = PLAN_FROM + 3 * BAR_PARTS + 1;
    for (let i = left; i <= right; i++) for (const j of [top, bottom]) f.light(i, j, { ink: gold, strength: s, glow: "near" });
    for (let j = top + 1; j < bottom; j++) for (const i of [left, right]) f.light(i, j, { ink: gold, strength: s, glow: "near" });
  }).on("stepDone");
  g.clip("flash-resumed", { seconds: FLASH, every: 2 }, (f, k, t) => {
    const s = 0.8 * fading(t);
    if (s <= 0) return;
    const cx = LAMP_COLUMNS[1] - 0.5, cy = LAMP_ROWS[1] + LAMP / 2 - 0.5, r = LAMP / 2 + 1 + 5 * (t / FLASH);
    for (let a = 0; a < 64; a++) {
      const angle = (2 * Math.PI * a) / 64;
      f.light(Math.round(cx + r * Math.cos(angle)), Math.round(cy + r * Math.sin(angle)), { ink: pale, strength: s, glow: "near" });
    }
  }).on("resumed");

  return g.doc();
}
