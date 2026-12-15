// The visit: now and then the man comes by the stone. He comes in from the window's right edge behind the near stem
// with his mug, walks to the stone, stands, looks up at the crystal a long while, takes a sip, and goes out the way he
// came, in his own frames (man.js), a pixel of his a tone cell in density 1, shaded in dots of his inks as the scene's
// own things are and lit by the fire through his surfaces as the stone is. He walks at his own pace, 12 pt a second,
// his walk's two frames held a third of a second each as his engine holds them, so a step moves him his step's length
// and he never slides. The visit never begins under a question, and one begun walks to its end; no signal reaches him,
// but the question's fire lights him where he stands.

const WALK_SPEED = 12;                                  // pt a second (Walker.walkSpeed)
const WALK_RATE = 3;                                    // the walk's frames a second (ManSprites)
const VISIT_EVERY = 2;                                  // ticks a frame of the clip: 12 frames a second
const BOX = { w: 23, h: 22 };                           // his box, facing right; his feet on its lowest row

// Seconds from the clip's start: in, standing with the mug, looking up, a sip, standing, out.
const VISIT_WALK = (PLACE.manEnters.x - PLACE.manStands.x) / WALK_SPEED;
const VISIT_PLAN = (() => {
  const plan = [], at = { t: 0 };
  const hold = (seconds, pose, frame, face) => {
    plan.push({ from: at.t, to: at.t + seconds, pose, frame, face: face || "rest" });
    at.t += seconds;
  };
  plan.push({ from: 0, to: VISIT_WALK, walk: -1 });
  at.t = VISIT_WALK;
  hold(2.5, "carry", 0);
  hold(4.5, "gaze", 0);
  hold(0.17, "gaze", 0, "blink");
  hold(6.3, "gaze", 0);
  hold(1, "carry", 0);
  hold(1, "sip", 0);
  hold(2, "sip", 1);
  hold(1, "sip", 0);
  hold(1.4, "carry", 0);
  hold(0.17, "carry", 0, "blink");
  hold(1.6, "carry", 0);
  plan.push({ from: at.t, to: at.t + VISIT_WALK, walk: 1 });
  return { steps: plan, seconds: Math.ceil(at.t + VISIT_WALK + 0.5) };
})();

// Where he is at t seconds into the visit: his feet's middle x, which way he faces, his pose, frame and face.
function visitAt(t) {
  const enters = PLACE.manEnters.x, stands = PLACE.manStands.x;
  for (const s of VISIT_PLAN.steps) {
    if (t >= s.to) continue;
    if (s.walk) {
      const into = Math.max(0, t - s.from);
      const x = s.walk < 0 ? enters - WALK_SPEED * into : stands + WALK_SPEED * into;
      return { x, right: s.walk > 0, pose: "carry", frame: Math.floor(into * WALK_RATE) % MAN.carry.length, face: "rest" };
    }
    return { x: stands, right: false, pose: s.pose, frame: s.frame, face: s.face };
  }
  return null;                                          // gone behind the near stem
}

// Looking up he holds his mug out in his front hand: gaze has his arms out at his sides and no mug, so the mug of
// carry's first frame (its steam, rows 8–11, and its body, rows 12–15) is laid against gaze's front hand, moved as
// far as that hand lies from carry's. It is his own drawing of the mug, never one of the scene's.
const MUG = { from: MAN.carry[0], dx: 3, dy: -1 };
function mugLetter(px, by) {
  const x = px - MUG.dx, y = by - MUG.dy, f = MUG.from;
  if (y < 8 || y > 15 || x < (y < 12 ? 21 : 20) || x > 24) return null;
  const c = f.rows[y - f.at[1]][x - f.at[0]];
  return c === "." ? null : c;
}

// The letter of his at a pixel of his box (bx across from its left, by down from its top), as he faces, or null.
function manLetter(state, bx, by) {
  const px = state.right ? bx : BOX.w - 1 - bx;         // facing left he is mirrored about his box's middle
  const frame = MAN[state.pose][state.frame];
  if (state.pose === "gaze") {
    const mug = mugLetter(px, by);
    if (mug) return mug;
  }
  if (frame.face) {
    const face = MAN.face[state.face];
    const fx = px - frame.face[0], fy = by - frame.face[1];
    if (fx >= 0 && fy >= 0 && fx < face.w && fy < face.h && face.rows[fy][fx] !== ".") return face.rows[fy][fx];
  }
  const sx = px - frame.at[0], sy = by - frame.at[1];
  if (sx < 0 || sy < 0 || sx >= frame.w || sy >= frame.h) return null;
  const c = frame.rows[sy][sx];
  return c === "." ? null : c;
}

// The parts of him shaded as forms, by their letters, his stars counted in the cap's so they do not break its runs.
// His line (`a`) parts them and is read on his whole silhouette; his stars, eyes and mug are marks laid flat.
const PART = { cap: "bcdefgh", face: "ijkl", body: "mno" };
const partOf = (c) => c === "a" ? "line" : PART.cap.includes(c) ? "cap" : PART.face.includes(c) ? "face" : "body";
// Where his light comes from, in the window (x right, y up, z toward the eye), so it stays on his left whichever way
// he faces: the fire's side (the lantern above him, the campfire low at his left, or the shelf up at his left), and the
// light he is shaded by, the fire's and the gap's above it together (`PLACE.manLight`, wood.js).
const MAN_FIRE = PLACE.manLight.fire;
const MAN_KEY = PLACE.manLight.key;
// How much of a pixel's tone is his sheet's own three tones (shadow, base, highlight), the rest the light on his form;
// the face is a dark screen, flat glass, and keeps more of its drawing.
const SHEET_SHARE = { cap: 0.4, face: 0.6, body: 0.35 };
// Turned toward the light by more than this, a tone is set on the nearest of his inks and lies smooth.
const FACING = 0.62;
// The side of him toward the fire takes its warm light: a pixel turned to the fire by more than this, give or take
// the scatter, is drawn in his fire-side surfaces, so the edge between his sides is a scatter of dots.
const FIRE_SIDE = 0.5, FIRE_SCATTER = 0.3;

// A pixel's surface and tone, given its letter and how its form lies to the light (`manNormals`); a letter his sheet
// does not use here is refused. A part's ramp is his line and his three inks, at tones 0, 1/3, 2/3 and 1. `seed`
// fixes the scatter to his drawing, so it stands still while he stands.
function manCell(S, c, lie, seed) {
  const m = S.man;
  switch (c) {
    case "e": case "g": return { surface: m.spot, tone: 0 };
    case "f": return { surface: m.spot, tone: 0.5 };
    case "l": return { surface: m.spot, tone: 1 };     // the eyes and the mug
  }
  const fire = lie.fire > FIRE_SIDE + FIRE_SCATTER * (h2(seed, 3.7) - 0.5);
  if (c === "a") return { surface: fire ? m.lineFire : m.line, tone: 0 };
  const part = partOf(c), sheet = { cap: "bcd", face: "ijk", body: "mno" }[part].indexOf(c) / 2;
  if (sheet < 0) throw new Error("visit: no ink for the man's letter " + JSON.stringify(c));
  const shade = SHEET_SHARE[part] * sheet + (1 - SHEET_SHARE[part]) * lie.key;
  let tone = 0.04 + 0.96 * shade;
  if (lie.key > FACING) tone = Math.max(1 / 3, Math.round(tone * 3) / 3);
  return { surface: fire ? m[part + "Fire"] : m[part], tone: clamp(tone, 0, 1) };
}

// How each of his pixels lies to the light: each part is read as a rounded form, its normal from where the pixel lies
// in its part's run along its row and down its column (the run his line bounds; for the line, his whole silhouette),
// so the shading follows his own silhouette in every frame. px is his pixels by row as the window shows them, null
// where he is not. Each is {key, fire}: how much it faces the light he is shaded by, and the fire.
function manNormals(px) {
  const H = px.length, W = px[0].length, out = px.map((row) => row.map(() => null));
  const same = (y, x, p) => y >= 0 && y < H && x >= 0 && x < W && px[y][x] !== null
    && (p === "line" || partOf(px[y][x]) === p);
  const dot = (n, d) => Math.max(0, n[0] * d[0] + n[1] * d[1] + n[2] * d[2]);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const c = px[y][x];
    if (c === null) continue;
    const p = partOf(c);
    let l = x, r = x, t = y, b = y;
    while (same(y, l - 1, p)) l--;
    while (same(y, r + 1, p)) r++;
    while (same(t - 1, x, p)) t--;
    while (same(b + 1, x, p)) b++;
    const nx = r > l ? 2 * (x - l) / (r - l) - 1 : 0;
    const ny = b > t ? 1 - 2 * (y - t) / (b - t) : 0;               // up is +
    const n = norm([nx * 0.9, ny * 0.7, Math.sqrt(Math.max(0.08, 1 - 0.8 * nx * nx - 0.5 * ny * ny))]);
    out[y][x] = { key: dot(n, MAN_KEY), fire: dot(n, MAN_FIRE) };
  }
  return out;
}

// 11: the visit, a tone clip in single points between the stems and the near stem, on the theme's own event.
function drawVisit(g, S) {
  g.event("visit", { every: 420 });
  const feet = PLACE.manStands.u, rise = (PLACE.manEnters.u - feet) / VISIT_WALK;
  const X0 = -8, X1 = BOX.w + 8, Y0 = -9;
  g.toneClip("visit", { seconds: VISIT_PLAN.seconds, every: VISIT_EVERY }, (f, k) => {
    const t = k * VISIT_EVERY / 24;
    const state = visitAt(t);
    if (!state) return;
    // His pixels on this frame as the window shows them (mirrored when he faces left), and how each lies to the light.
    const px = [];
    for (let by = Y0; by < BOX.h; by++) {
      const row = [];
      for (let bx = X0; bx < X1; bx++) row.push(manLetter(state, bx, by));
      px.push(row);
    }
    const lies = manNormals(px);
    // His feet rise to where he comes in as he goes back toward the edge, so the floor he walks on runs on behind the stem.
    const walked = Math.abs(state.x - PLACE.manStands.x) / WALK_SPEED;
    const u0 = feet + Math.round(rise * walked);
    const left = state.x - BOX.w / 2;
    eachCellIn(f, left + X0, left + X1, u0 - 1, u0 + BOX.h - Y0, (i, j, x, u) => {
      const bx = Math.floor(x - left), by = BOX.h - 1 - Math.floor(u - u0);
      if (bx < X0 || bx >= X1 || by < Y0 || by >= BOX.h) return;
      const c = px[by - Y0][bx - X0];
      if (c) f.tone(i, j, manCell(S, c, lies[by - Y0][bx - X0], bx * 31 + by * 7));
    });
  }).on("visit", { finishes: true }).when("!asking");
}
