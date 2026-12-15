// The spirits: now and then small pale creatures of the wood come out from behind the stems and the stone, curious and
// shy. One comes out from behind the leftmost stem, looks toward the crystal, climbs the stem a way, peeks round it and
// comes down and goes back behind it; one comes out from behind the stone's left flank, stops and looks up at the
// crystal; and the smallest climbs up from behind the stone onto its shoulder, looks, and sinks back. They keep to the
// left of the stone's crown, so when the man comes by on its right at the same time they never cross him.
//
// They are our own creatures, three proposals (`cozy.value("spirit")`), each drawn as a figure of a point a pixel and
// shaded in tone as the man is: each part read as a rounded form, smooth where it faces the light and sinking into dots
// where it turns from it, and taking the fire's light through its surfaces. Their own faint light is their pale ink,
// paler than anything beside them but the fire, and never a lamp.
//   moss:   a small pale round body under a cushion of moss with a sprig, two tiny warm glints, stubby legs; it
//           waddles and climbs in short hops.
//   lichen: slender and pale with long thin limbs and a cap like a lichen's cup, no face but a faint glint; it climbs
//           hand over hand.
//   pebble: a pale grey stone on short legs with lichen specks on its back and a faint glint at its front; it waddles
//           and clings to the bark as it climbs, a step and a hold.

const SPIRIT = cozy.value("spirit", "lichen");
const SPIRIT_EVERY = 2;                                 // ticks a frame of the clip: 12 frames a second

// Each kind's figure, facing right, its feet on its last row. Letters: `b` body, `l` a limb, `t` the head's own part
// (the moss's cushion, the lichen's cup, the pebble's specks), `r` the cup's pale rim, `e` the glint. A row marked in
// `drop` (`climbDrop` for the climbing figure) is left out for the middle size (the first) and the small (both), so no
// two of them are alike.
const SPIRIT_KINDS = {
  moss: {
    stand: ["...t.t.", "..ttt..", ".ttttt.", ".bbbbb.", "bbbebeb", "bbbbbbb", "bbbbbbb", ".bbbbb.", ".l...l."],
    drop: [6, 5],
    climbDrop: [5, 4],
    // A waddle: the body rises a point on legs drawn together, then sinks on legs apart.
    walk: (rows) => rows.slice(0, -1).concat(["..l.l..", "..l.l.."]),
    climb: [".t.t.t.", "..ttt..", ".ttttt.", "lbbbbbl", ".bbbbb.", ".bbbbb.", "lbbbbbl", ".bbbbb.", ".l...l."],
    climbOther: (rows) => rows.map((r, k) => k === 3 ? ".bbbbb." : k === 6 ? "lbbbbbl" : k === rows.length - 1 ? "..l.l.." : r),
    walkSpeed: 4.5,                                     // pt a second, a point a step
    // Short hops: three points in a quarter of a second, then a rest.
    climbStep: (tau) => { const hop = 0.85, n = Math.floor(tau / hop); const into = tau - n * hop;
      return 3 * n + clamp(Math.floor((into - 0.45) * 12), 0, 3); },
    climbRate: 3 / 0.85,
    climbHeight: 16,                                    // how far up the stem it goes, in points
    tilt: 3,                                            // the rows from the top a tilt moves
  },
  lichen: {
    // The cup a goblet seen from the side: its pale rim standing up at both ends, open between them.
    stand: [".r...r.", ".rtttr.", "..ttt..", "..bbe..", "..bbb..", ".l.b.l.", "l..b..l", "...b...", "..l.l..", ".l...l."],
    drop: [7, 4],
    climbDrop: [6, 3],
    walk: (rows) => rows.slice(0, -2).map((r, k) => k === 5 ? "..lbl.." : k === 6 ? ".l.b.l." : r)
      .concat(["..ll...", "...l.l."]),
    climb: ["lr...r.", "lrtttr.", ".lttt..", "..bbb..", "..bbb.l", "...b.l.", "...b...", "...b...", ".l..l..", ".l...l."],
    climbOther: (rows) => rows.map((r) => r.split("").reverse().join("")),
    walkSpeed: 5.5,
    // Hand over hand: a point a reach, four reaches a second.
    climbStep: (tau) => Math.floor(tau * 4),
    climbRate: 4,
    climbHeight: 26,
    tilt: 4,
  },
  pebble: {
    stand: ["...bbbb..", ".bbbtbbb.", "bbtbbbbtb", "bbbbbbbbe", "bbbbbbbbb", ".bbbbbbb.", ".l....l.."],
    drop: [4, 1],
    climbDrop: [3, 1],
    // A waddle: the stone rocks forward a point on legs drawn in.
    walk: (rows) => rows.slice(0, -1).map((r, k) => k === 0 ? "....bbbb." : r).concat(["..l..l..."]),
    climb: [".l.bbb.l.", "..bbtbb..", ".btbbbtb.", ".bbbbbbb.", "..bbbbb..", ".l.....l."],
    climbOther: (rows) => rows.map((r, k) => k === 0 ? "l..bbb..l" : k === rows.length - 1 ? "..l...l.." : r),
    walkSpeed: 4,
    // Clinging: a step, a step, a hold.
    climbStep: (tau) => { const n = Math.floor(tau / 0.75); const into = tau - n * 0.75;
      return 2 * n + clamp(Math.floor(into / 0.25), 0, 2); },
    climbRate: 2 / 0.75,
    climbHeight: 10,
    tilt: 3,
  },
};
const SPIRIT_KIND = SPIRIT_KINDS[SPIRIT];
if (!SPIRIT_KIND) throw new Error("spirits: no spirit called " + JSON.stringify(SPIRIT) + "; they are "
  + Object.keys(SPIRIT_KINDS).join(", "));

// A figure of a size (0 the largest, 1 the middle, 2 the smallest) in a pose: stand, walk, tilt, climb, climbOther
// (the other hand up) or tiltClimb (a peek round the stem while it clings).
function spiritRows(size, pose) {
  const k = SPIRIT_KIND;
  const climbing = pose === "climb" || pose === "climbOther" || pose === "tiltClimb";
  const base = climbing ? k.climb : k.stand;
  let rows = pose === "walk" ? k.walk(base) : pose === "climbOther" ? k.climbOther(base) : base.slice();
  const drop = (climbing ? k.climbDrop : k.drop).slice(0, size);
  rows = rows.filter((_, r) => !drop.includes(r));
  if (pose === "tilt" || pose === "tiltClimb") {
    // The head cocks a point toward where it looks: its top rows moved a point forward.
    rows = rows.map((r, n) => n < k.tilt ? "." + r.slice(0, -1) : r);
  }
  return rows;
}

// ---- where they go -------------------------------------------------------------------------------------------------
// The stem the climber goes up: the leftmost, which stands clear of the stone (STEMS in wood.js), and the stone's
// shoulder left of the crown, where the smallest comes up. Everything they do lies left of `SPIRITS_KEEP_LEFT`.
const SPIRIT_STEM = STEMS[0];
const SPIRITS_KEEP_LEFT = PLACE.root.x;
const SHOULDER_X = 84;

// The middle of a stem at u, rounded to a point, as the stem's own drawing has it.
function stemMid(s, u) {
  const rise = Math.max(0, u - s.foot);
  return Math.round(s.x + s.lean * rise / HEIGHT + 0.8 * fbm(u / 60, s.seed));
}
// The feet's row on the stone's top at x, the first whole point over it.
const onStone = (x) => Math.ceil(stoneTopAt(x));

// One spirit's plan: steps in seconds from the clip's start, built one after another. Each step says where its feet
// are, which way it faces, its pose and what it is behind (`stem`, `stone` or nothing).
function spiritPlan(size, start, build) {
  const steps = [], at = { t: start, x: 0, u: 0, right: true, behind: null };
  const k = SPIRIT_KIND;
  const api = {
    from(x, u, right, behind) { Object.assign(at, { x, u, right, behind }); return api; },
    hold(seconds, pose) {
      steps.push({ from: at.t, to: at.t + seconds, x: at.x, u: at.u, right: at.right, behind: at.behind, pose: pose || "stand" });
      at.t += seconds; return api;
    },
    turn() { at.right = !at.right; return api; },
    behind(what) { at.behind = what; return api; },
    // Walk to x on the floor, or along the stone's top when `stone`, a point a step at its kind's pace.
    walk(x, stone) {
      const points = Math.abs(x - at.x), seconds = points / k.walkSpeed, x0 = at.x, dir = Math.sign(x - at.x);
      at.right = dir > 0;
      steps.push({ from: at.t, to: at.t + seconds, walk: { x0, dir, points, stone }, u: at.u, right: at.right, behind: at.behind });
      at.t += seconds; at.x = x; if (stone) at.u = onStone(x); return api;
    },
    // Climb the stem (or out of the stone's back) to u, at its kind's pace; down is a little quicker.
    climb(u, stem, quick) {
      const points = Math.abs(u - at.u), rate = k.climbRate * (quick || 1), seconds = points / rate + 0.1, u0 = at.u;
      steps.push({ from: at.t, to: at.t + seconds, climb: { u0, dir: Math.sign(u - at.u), points, stem, quick: quick || 1 },
        x: at.x, right: at.right, behind: at.behind });
      at.t += seconds; at.u = u; return api;
    },
    rise(u) {
      // Up from behind the stone onto its top, stepping: a point a step, facing out.
      const points = u - at.u, seconds = Math.abs(points) / k.walkSpeed * 1.4, u0 = at.u;
      steps.push({ from: at.t, to: at.t + seconds, rise: { u0, dir: Math.sign(points), points: Math.abs(points) },
        x: at.x, right: at.right, behind: at.behind });
      at.t += seconds; at.u = u; return api;
    },
  };
  build(api);
  return { size, steps, end: at.t };
}

// The first x right of a stem where a figure of that size standing at u lies wholly clear of it in every walking pose,
// so it can pass from behind the stem to before it (or back) without a cell of it changing.
function clearOfStem(s, size, u) {
  const widest = Math.max(...["stand", "walk", "tilt"].map((pose) => spiritRows(size, pose)[0].length));
  const tallest = Math.max(...["stand", "walk", "tilt"].map((pose) => spiritRows(size, pose).length));
  for (let x = s.x; ; x++) {
    const left = x - Math.floor(widest / 2) - 1;
    let clear = true;
    for (let dx = 0; dx <= widest + 1 && clear; dx++) {
      for (let du = 0; du < tallest && clear; du++) if (stemAt(s, left + dx + 0.5, u + du + 0.5)) clear = false;
    }
    if (clear) return x;
  }
}

const SPIRIT_PLANS = (() => {
  const stem = SPIRIT_STEM, foot = stem.foot;
  const stand = foot, up = foot + SPIRIT_KIND.climbHeight;
  const out = clearOfStem(stem, 0, stand);
  const plans = [];
  // The climber, the largest: out from behind the leftmost stem until it stands clear of the stem's flared foot, a look
  // toward the crystal, up the stem a way, a peek round it toward the stone, down, out clear of the stem again, and back
  // behind it.
  plans.push(spiritPlan(0, 0.2, (p) => p.from(stem.x + 2, stand, true, "stem")
    .walk(out).behind(null).hold(0.4).hold(1.4, "tilt").hold(0.3)
    .walk(stemMid(stem, stand)).hold(0.4, "climb")
    .climb(up, stem).hold(0.6, "climb").hold(1.6, "tiltClimb").hold(0.4, "climb")
    .climb(stand, stem, 1.3).hold(0.3, "climb")
    .walk(out).behind("stem").walk(stem.x - 2)));
  // The walker: out from behind the stone's left flank on the floor, a stop, a turn and a long look up at the crystal,
  // and back behind the stone.
  plans.push(spiritPlan(1, 6, (p) => p.from(78, 28, false, "stone")
    .walk(58).hold(0.8).turn().hold(0.6).hold(1.8, "tilt").hold(1)
    .walk(80)));
  // The shy one, the smallest: up from behind the stone onto its left shoulder, a look at the crystal, a few steps
  // along the top toward it, another look, and back down behind the stone.
  const top = onStone(SHOULDER_X);
  plans.push(spiritPlan(2, 11, (p) => p.from(SHOULDER_X, top - 8, true, "stone")
    .rise(top).hold(1).hold(1.6, "tilt").walk(SHOULDER_X + 6, true).hold(0.6).hold(1.2, "tilt")
    .walk(SHOULDER_X, true).hold(0.4).rise(top - 8)));
  return plans;
})();
const SPIRITS_SECONDS = Math.ceil(Math.max(...SPIRIT_PLANS.map((p) => p.end)) + 0.5);
if (SPIRITS_SECONDS > 30) throw new Error("spirits: their clip runs " + SPIRITS_SECONDS + " s, over 30");

// Where a spirit is at t seconds: its feet's middle (x, u), which way it faces, its pose and what it is behind; or
// null when it is not out.
function spiritAt(plan, t) {
  const k = SPIRIT_KIND;
  for (const s of plan.steps) {
    if (t < s.from) return null;
    if (t >= s.to) continue;
    const into = t - s.from;
    if (s.walk) {
      const n = Math.min(s.walk.points, Math.floor(into * k.walkSpeed));
      const x = s.walk.x0 + s.walk.dir * n;
      return { x, u: s.walk.stone ? onStone(x) : s.u, right: s.right, behind: s.behind, pose: n % 2 ? "walk" : "stand" };
    }
    if (s.climb) {
      const n = Math.min(s.climb.points, k.climbStep(into * s.climb.quick));
      const u = s.climb.u0 + s.climb.dir * n;
      return { x: stemMid(s.climb.stem, u), u, right: s.right, behind: s.behind, pose: n % 2 ? "climbOther" : "climb" };
    }
    if (s.rise) {
      const n = Math.min(s.rise.points, Math.floor(into * k.walkSpeed / 1.4));
      return { x: s.x, u: s.rise.u0 + s.rise.dir * n, right: s.right, behind: s.behind, pose: n % 2 ? "walk" : "stand" };
    }
    return { x: s.x, u: s.u, right: s.right, behind: s.behind, pose: s.pose };
  }
  return null;
}

// ---- how they are shaded -------------------------------------------------------------------------------------------
// Their light, fixed in the window: from the gap above and a little to the right, toward the crystal and the fire.
const SPIRIT_KEY = norm([0.45, 0.8, 0.4]);
const spiritPart = (c) => c === "b" ? "body" : c === "l" ? "limb" : c === "e" ? "glint" : "head";

// How each pixel of a figure lies to the light, as the man's are read (visit.js, `manNormals`): each part a rounded
// form, its normal from where the pixel lies in its part's run along its row and down its column.
function spiritLies(px) {
  const H = px.length, W = px[0].length;
  const same = (y, x, p) => y >= 0 && y < H && x >= 0 && x < W && px[y][x] !== null && spiritPart(px[y][x]) === p;
  return px.map((row, y) => row.map((c, x) => {
    if (c === null) return 0;
    const p = spiritPart(c);
    let l = x, r = x, t = y, b = y;
    while (same(y, l - 1, p)) l--;
    while (same(y, r + 1, p)) r++;
    while (same(t - 1, x, p)) t--;
    while (same(b + 1, x, p)) b++;
    const nx = r > l ? 2 * (x - l) / (r - l) - 1 : 0, ny = b > t ? 1 - 2 * (y - t) / (b - t) : 0;
    const n = norm([nx * 0.9, ny * 0.75, Math.sqrt(Math.max(0.1, 1 - 0.8 * nx * nx - 0.55 * ny * ny))]);
    return Math.max(0, n[0] * SPIRIT_KEY[0] + n[1] * SPIRIT_KEY[1] + n[2] * SPIRIT_KEY[2]);
  }));
}

// A pixel's surface and tone: smooth on one of its inks where it faces the light, a tone between them (in dots) where
// it turns away; its limbs in its shade; its glint its own.
function spiritCell(S, c, lie) {
  const m = S.spirit;
  const part = spiritPart(c);
  if (part === "glint") return { surface: m.glint, tone: 1 };
  if (c === "r") return { surface: m.head, tone: 1 };
  if (part === "limb") return { surface: m.body, tone: SPIRIT === "lichen" ? 0.4 : 0.3 };
  // The head's own part (the moss's cushion, the lichen's cup, the pebble's specks) is never in deep shade, so it
  // reads against the dark wood.
  let tone = (part === "head" ? 0.35 : 0.08) + (part === "head" ? 0.65 : 0.92) * lie;
  if (lie > 0.62) tone = Math.max(0.5, Math.round(tone * 2) / 2);
  return { surface: part === "body" ? m.body : m.head, tone: clamp(tone, 0, 1) };
}

// Whether what it is behind covers (x, u): the stone's body, or the stem's.
function spiritHidden(behind, x, u) {
  if (behind === "stone") return stoneIn(x, u) < 1 && u >= STONE.foot - 2;
  if (behind === "stem") return stemAt(SPIRIT_STEM, x, u) !== null;
  return false;
}

// The cells of a spirit's figure at a state, as the window shows them: [x, u, letter] at each cell's centre in points
// (a point a cell in density 1), and whether what it is behind covers it.
function spiritCells(plan, state) {
  const rows = spiritRows(plan.size, state.pose), H = rows.length, W = rows[0].length;
  const left = state.x - Math.floor(W / 2), out = [];
  rows.forEach((r, by) => r.split("").forEach((c, bx) => {
    if (c === ".") return;
    const px = state.right ? bx : W - 1 - bx;
    const x = left + px + 0.5, u = state.u + (H - 1 - by) + 0.5;
    out.push({ x, u, c, hidden: spiritHidden(state.behind, x, u) });
  }));
  return out;
}

// Held at the bake, for every proposal and every frame of the clip: no cell of a spirit lies right of
// `SPIRITS_KEEP_LEFT`, the stone's crown, so the man by the stone's right never meets one; and when a spirit comes out
// from behind the stem or the stone, or goes back, no cell of it changes between shown and hidden on that frame, so it
// never pops in or out over the bark.
(() => {
  for (const plan of SPIRIT_PLANS) {
    let last = null;
    for (let k = 0; k * SPIRIT_EVERY / 24 < SPIRITS_SECONDS; k++) {
      const t = k * SPIRIT_EVERY / 24, state = spiritAt(plan, t);
      if (state) {
        const cells = spiritCells(plan, state);
        const right = Math.max(...cells.map((c) => c.x + 0.5));
        if (right > SPIRITS_KEEP_LEFT) {
          throw new Error("spirits: the " + ["largest", "middle", "smallest"][plan.size] + " stands at x " + right
            + " at " + t.toFixed(2) + " s, right of the stone's crown at " + SPIRITS_KEEP_LEFT);
        }
        if (last && last.behind !== state.behind) {
          const was = spiritCells(plan, Object.assign({}, state, { behind: last.behind }));
          if (was.some((c, n) => c.hidden !== cells[n].hidden)) {
            throw new Error("spirits: the " + ["largest", "middle", "smallest"][plan.size] + " pops out from "
              + (last.behind || state.behind) + " at " + t.toFixed(2) + " s: it passes from behind it while it overlaps it");
          }
        }
      }
      last = state;
    }
  }
})();

// Laid after the stone, so they can stand on it and climb over the stem; where a spirit is behind the stone or the
// stem, the cells those cover are left out, so it comes out from behind them and goes back as the man does.
function drawSpirits(g, S) {
  g.event("spirits", { every: 300 });
  g.toneClip("spirits", { seconds: SPIRITS_SECONDS, every: SPIRIT_EVERY }, (f, k) => {
    const t = k * SPIRIT_EVERY / 24;
    for (const plan of SPIRIT_PLANS) {
      const state = spiritAt(plan, t);
      if (!state) continue;
      const rows = spiritRows(plan.size, state.pose);
      const H = rows.length, W = rows[0].length;
      // Its pixels as the window shows them, mirrored when it faces left.
      const px = rows.map((r) => r.split("").map((c) => c === "." ? null : c));
      if (!state.right) px.forEach((r) => r.reverse());
      const lies = spiritLies(px);
      const left = state.x - Math.floor(W / 2), u0 = state.u;
      eachCellIn(f, left, left + W, u0, u0 + H, (i, j, x, u) => {
        const bx = Math.floor(x - left), by = H - 1 - Math.floor(u - u0);
        if (bx < 0 || bx >= W || by < 0 || by >= H) return;
        const c = px[by][bx];
        if (!c || spiritHidden(state.behind, x, u)) return;
        f.tone(i, j, spiritCell(S, c, lies[by][bx]));
      });
    }
  }).on("spirits", { finishes: true }).when("!asking");
}

// ---- their inks and surfaces ---------------------------------------------------------------------------------------
// [night, dawn, dusk, day]. Each body a ramp of its shade, its middle and its pale, the pale the brightest thing near
// them but the fire, so they seem to carry a faint light of their own; their shade never as dark as the floor.
const SPIRIT_INK = {
  moss: {
    body: [["#34444c", "#7a8a8c", "#cad6cc"], ["#54485a", "#a0909e", "#ead8dc"], ["#583e46", "#a8888a", "#f2d6c8"],
      ["#56604a", "#a0a88c", "#e8ecd2"]],
    glint: [["#a8742c", "#ffc870"], ["#b07848", "#ffd8a8"], ["#b46c38", "#ffcc96"], ["#9c7030", "#ffd890"]],
  },
  lichen: {
    body: [["#323e48", "#8094a0", "#d6e2e6"], ["#524658", "#a898ac", "#f0e4ec"], ["#563e48", "#b0909a", "#f4dcd4"],
      ["#545e4c", "#a8b098", "#eef2dc"]],
    head: [["#1e3228", "#5e8070", "#b4d4bc"], ["#3c3c42", "#8a9488", "#d8e0c8"], ["#423638", "#94907a", "#e0d4ac"],
      ["#48583a", "#8ca86a", "#d6e6a6"]],
    glint: [["#8094a0", "#c4e4f0"], ["#a898ac", "#f8eef8"], ["#b0909a", "#fce8e0"], ["#a8b098", "#f8fcec"]],
  },
  pebble: {
    body: [["#2c323e", "#6c7686", "#b8c0cc"], ["#484050", "#948898", "#ded2da"], ["#4a3a42", "#9a848a", "#e6cec6"],
      ["#4c5048", "#9c9e92", "#e2e2d6"]],
    head: [["#56684e", "#b4c890"], ["#8a8a6a", "#e0dcaa"], ["#907a5a", "#e8cc94"], ["#86964e", "#dce690"]],
    glint: [["#6c7686", "#dce8f0"], ["#948898", "#fff0f6"], ["#9a848a", "#ffe8e0"], ["#9c9e92", "#fcfcf0"]],
  },
};

// Their inks, made with every other ink before anything is drawn: by part, each a list of inks of its ramp.
function makeSpiritInks(g) {
  const kind = SPIRIT_INK[SPIRIT], out = {};
  for (const part of Object.keys(kind)) {
    out[part] = kind[part][0].map((_, k) => g.ink(kind[part].map((light) => light[k])));
  }
  return out;
}

// Their surfaces: the body dithered in fine blue dots as the man's and the stone's are, taking a little of the fire's
// light; the head's own part likewise (the moss's cushion is the stone's own moss); the glint smooth, taking none.
function spiritSurfaces(g, ink, moss) {
  const m = ink.spirit;
  const dotted = (ramp) => g.surface({ ramp, dither: 1, grain: 0.5, threshold: "blue", takes: 0.5 });
  return { body: dotted(m.body), glint: g.surface({ ramp: m.glint, dither: 0 }),
    head: SPIRIT === "moss" ? moss : dotted(m.head) };
}
