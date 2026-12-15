// The visit: now and then the man comes by the stone. He comes in from the window's right edge behind the near stem
// with his mug, walks to the stone, stands, looks up at the crystal a long while, takes a sip, and goes out the way he
// came, in his own frames (man.js), a pixel of his a tone cell in density 1, lit by the core as the stems are. He walks
// at his own pace, 12 pt a second, his walk's two frames held a third of a second each as his engine holds them, so a
// step moves him his step's length and he never slides. The visit never begins under a question, and one begun walks
// to its end; no signal reaches him.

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

// A letter's surface and tone; a letter his sheet does not use here is refused.
function manCell(S, c) {
  const m = S.man;
  switch (c) {
    case "a": return { surface: m.line, tone: 0 };
    case "b": case "c": case "d": return { surface: m.cap, tone: "bcd".indexOf(c) / 2 };
    case "i": case "j": case "k": return { surface: m.face, tone: "ijk".indexOf(c) / 2 };
    case "m": case "n": case "o": return { surface: m.body, tone: "mno".indexOf(c) / 2 };
    case "e": case "g": return { surface: m.spot, tone: 0 };
    case "f": return { surface: m.spot, tone: 0.5 };
    case "l": return { surface: m.spot, tone: 1 };     // the eyes and the mug
    default: throw new Error("visit: no ink for the man's letter " + JSON.stringify(c));
  }
}

// The core's warmth on him (`manLight` warm): the core always burns, up on the stone to his left, so the side of him
// toward it carries a dim warm rim drawn in dots, as the fire's light climbing the stems is: on the pixels of each
// row nearest the core (the first three of his silhouette from the left), sparse on the edge and sparser inward, a
// little denser low down, never a wash, and never on his stars, eyes or mug, so his own three tones still read.
// The dots are fixed to the drawing, so they stand still while he stands and change only with his frame. It cannot
// brighten under the question: a clip cannot change with a signal. With `shade` the stone shades him and he has none.
const RIM = [0.55, 0.28, 0.1];
function rimDot(key, by, d) {
  if (MAN_LIGHT !== "warm" || d >= RIM.length) return null;
  const low = clamp(by / (BOX.h - 1), 0, 1);
  if (h3(key, by * 1.7, d * 3.1) >= RIM[d] * (0.6 + 0.5 * low)) return null;
  return 0.18 + 0.16 * h2(by + key, d * 5.3) + 0.1 * low;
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
    // His pixels on this frame, and where each row of him begins on the side toward the core (his box's left).
    const px = [], edge = [];
    for (let by = Y0; by < BOX.h; by++) {
      const row = [];
      for (let bx = X0; bx < X1; bx++) {
        const c = manLetter(state, bx, by);
        row.push(c);
        if (c && edge[by - Y0] === undefined) edge[by - Y0] = bx;
      }
      px.push(row);
    }
    const key = 1 + "stand walk carry turn gaze cup sip".split(" ").indexOf(state.pose) * 7 + state.frame * 3
      + (state.right ? 50 : 0);
    // His feet rise to where he comes in as he goes back toward the edge, so the floor he walks on runs on behind the stem.
    const walked = Math.abs(state.x - PLACE.manStands.x) / WALK_SPEED;
    const u0 = feet + Math.round(rise * walked);
    const left = state.x - BOX.w / 2;
    eachCellIn(f, left + X0, left + X1, u0 - 1, u0 + BOX.h - Y0, (i, j, x, u) => {
      const bx = Math.floor(x - left), by = BOX.h - 1 - Math.floor(u - u0);
      if (bx < X0 || bx >= X1 || by < Y0 || by >= BOX.h) return;
      const c = px[by - Y0][bx - X0];
      if (!c) return;
      const warm = "efgl".includes(c) ? null : rimDot(key, by, bx - edge[by - Y0]);
      f.tone(i, j, warm === null ? manCell(S, c) : { surface: S.climb, tone: warm });
    });
  }).on("visit", { finishes: true }).when("!asking");
}
