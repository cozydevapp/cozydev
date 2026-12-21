// cozy.js: the library a cozydev theme is written against. `cozydev-theme bake` runs it, then the theme's
// sources, then the theme's generate({seed}), whose result must be what t.doc() returns: the scene file
// the app reads (CozyCore's SceneDoc). Nothing here runs in the app.
//
// Plain ES2023 with no dependencies, written for the bake's locked QuickJS-ng: there is no RegExp (a
// regex literal is a SyntaxError, in a theme too), no Date, no Math.random (use cozy.rand), and no job
// loop, so nothing asynchronous ever finishes. Every call checks its arguments against the rules of
// SceneDocReader and throws a plain Error naming the call and what is wrong, so the bake's error, with
// the line in the theme it came from, says what to change. A call that throws leaves nothing behind:
// names, ids and counts are added only once it has passed. The rules that need the whole doc are
// checked by t.doc(): names that resolve, exactly one man, and the reader's file cap of 4 MiB
// (4 194 304 bytes) on the text the bake writes, which a doc can pass well within the shape caps,
// since a polygon point costs about 45 bytes. The few rules left to the reader, which runs on every
// bake, are the share of time the theme's events are up, how fast a track moves an item, whether every
// place the man is sent to can be walked to from the alarm's place, and where the garden's ends stand
// (left then right from the same edge, at most 56 scene pixels apart).
//
// A flipbook's draw runs once a frame, inside t.flipbook: it makes no other flipbook, and its f works
// only while it runs.
//
// A plate is a list of shapes in scene pixels (1 pt), each in one ink of its palette and perhaps toned
// by a halftone screen; a flipbook's frame is the same kind of list. Shapes are data the engine draws,
// never rasterised here. Every coordinate and length of a shape is rounded to 1/16 scene pixel at the
// call, before it is checked, so what is checked is what the doc holds.

(function () {
  "use strict";

  // The engine's own Error, kept before a theme runs. The bake locks how its stack is made (stackTraceLimit and
  // prepareStackTrace), so its stack is QuickJS-ng's text, a line a frame: "    at <name> (<file>:<line>:<col>)".
  const NativeError = Error;
  const LIBRARY_FILES = ["cozy.js", "grid.js"];

  // The theme's rows that led to this call, innermost first, as [[file, line], …]: each frame's last parenthesised
  // place, since a function's name may itself hold parentheses, without this library's frames and native ones. It is
  // the theme's claim: the bake keeps a row only when its file is one of the manifest's sources and the line within it.
  function chainHere() {
    const stack = new NativeError().stack;
    const chain = [];
    if (typeof stack !== "string") return chain;
    for (const frame of stack.split("\n")) {
      if (!frame.endsWith(")")) continue;
      const open = frame.lastIndexOf(" (");
      if (open < 0) continue;
      const place = frame.slice(open + 2, -1);
      const column = place.lastIndexOf(":");
      const row = column > 0 ? place.lastIndexOf(":", column - 1) : -1;
      if (row <= 0) continue;
      const file = place.slice(0, row);
      const line = Number(place.slice(row + 1, column));
      if (!Number.isInteger(line) || line < 1 || LIBRARY_FILES.includes(file)) continue;
      chain.push([file, line]);
    }
    return chain;
  }

  // The rows of the theme built last, which cozy.rows() gives the bake: {things: {"<kind>:<name>": chain},
  // plateShapes: {"<plate>": [chain, …]}}.
  let rows = {things: {}, plateShapes: {}};

  // The values a theme declares with cozy.value, by name: {default, chain}. The bake gives the overrides it was asked
  // for as COZY_VALUES, a list of [name, text] pairs; `read` holds the names a call took, and cozy.rows() gives the
  // overrides no call took as `unread`.
  const OVERRIDES = new Map(Array.isArray(globalThis.COZY_VALUES) ? globalThis.COZY_VALUES : []);
  const declared = new Map();
  const read = new Set();

  function valueName(name) {
    if (typeof name !== "string" || name.length < 1 || name.length > 64) return false;
    for (const ch of name) {
      const ok = (ch >= "a" && ch <= "z") || (ch >= "A" && ch <= "Z") || (ch >= "0" && ch <= "9")
        || ch === "-" || ch === "_" || ch === ".";
      if (!ok) return false;
    }
    return true;
  }

  // A value the theme lets the bake change: `fallback` is a number, a string or a boolean, and the call gives the
  // override the bake was given for `name`, read as the sort of `fallback`, or `fallback` itself.
  function value(name, fallback) {
    const where = "cozy.value(" + show(name) + ")";
    if (!valueName(name)) fail(where, "the name is letters, digits, - _ and . and at most 64 of them");
    const sort = typeof fallback;
    if (!(sort === "string" || sort === "boolean" || (sort === "number" && Number.isFinite(fallback)))) {
      fail(where, "the default is a finite number, a string or true or false, not " + show(fallback));
    }
    const before = declared.get(name);
    if (before !== undefined) {
      if (before.default !== fallback) {
        fail(where, "is declared twice with two defaults, " + show(before.default) + " and " + show(fallback));
      }
    } else {
      declared.set(name, {default: fallback, chain: chainHere()});
    }
    read.add(name);
    if (!OVERRIDES.has(name)) return fallback;
    const text = OVERRIDES.get(name);
    if (sort === "string") return text;
    if (sort === "boolean") {
      if (text !== "true" && text !== "false") fail(where, "the value is true or false, not " + show(text));
      return text === "true";
    }
    const parsed = text.trim() === "" ? NaN : Number(text);
    if (!Number.isFinite(parsed)) fail(where, "the value is a number, not " + show(text));
    return parsed;
  }

  // What the bake reads after generate: the things' and plates' rows, each declared value with its default and the
  // chain of its first call, and the names of the overrides no call read.
  function allRows() {
    const values = dict();
    for (const [name, entry] of declared) values[name] = {default: entry.default, chain: entry.chain};
    const unread = [];
    for (const name of OVERRIDES.keys()) if (!read.has(name)) unread.push(name);
    return {things: rows.things, plateShapes: rows.plateShapes, values, unread};
  }

  // SceneDocReader.Caps, and the sets the reader knows.
  const CAPS = {
    fileBytes: 4 << 20,
    layers: 16, palettes: 32, colors: 31, paletteStops: 12, plates: 64, plateSide: 1024, shapesPerPlate: 256,
    shapes: 16384, polygonPoints: 64, lineWidth: [1, 64], screenPitch: [3, 64], sprites: 64, frameSide: 1024,
    framesPerFlipbook: 128, playPerFlipbook: 1440, shapesPerFrame: 64, frames: 1536, places: 96, paths: 128, tracks: 32, trackKeys: 128,
    trackLoop: 600, schedules: 32, routine: 16, scripts: 16, scriptSteps: 32, carried: 16, carryNames: 16, coordinate: 4096, variants: 8,
    mixStops: 8, mixPlaces: 8, itemsPerLayer: 256, items: 1024, shown: 32, scriptSchedules: 4, atoms: 8,
    weight: 1000, fps: 24, stepSeconds: 600, slotSeconds: [1, 366 * 86400], salt: 1000000, seaLights: 4, lights: 16,
    stormMax: 64, doorSeconds: 2, hiddenSeconds: 60, liftPoints: 64, rainLands: 8, wayKeys: 48, waySeconds: 4,
    aloft: 4, passageSeconds: 1.5, airHeight: 96, airStep: 6, airSeconds: 3, rideTracks: [2, 8],
  };
  // The place a step names to go where the thing its script carries is set down (ScriptStep.carriedPlace), and the
  // reader's words for what it refuses about it.
  const CARRIED_PLACE = "carried";
  const CARRIED_WORDS = {
    before: "a step goes to \"carried\", where the thing it carries is set down, only after a step that carries one",
    none: (thing) => "a step goes to \"carried\", where the thing it carries is set down, and " + show(thing) + " has no setDown",
    name: "\"carried\" is where a step goes to set a carried thing down, not a place's name",
  };
  // The man's box in points (ManSprites.pointSize), the 16 pt the klump on his cap reaches over it, the most he moves a
  // tick as drawn, and how long he is out of sight at least on an edge with ways (SceneDocValidation).
  const MAN_BOX = {width: 23, height: 22};
  const WAY_KLUMP_RISE = 16;
  const WAY_STEP = 12;
  const WAY_HIDDEN = 0.5;
  const DOORWAY_IN = 1, DOORWAY_OUT = 0.4;
  // How an arc's steps fall off: a rise ("out") ends on 0.3 of its first step, a fall ("in") starts from rest, its
  // steps growing as 1, 2, 3 ….
  const ARC_TAIL = 0.3;
  // A carve's defaults: a drawing held at least a sixth of a second, the lean looking a quarter of a second ahead, a
  // drawing he left not shown again for half a second, and the share of the step a tick the lean's damping takes
  // (forward and back); and the most points it takes.
  const CARVE_HOLD = 4, CARVE_AHEAD = 6, CARVE_AGAIN = 12, CARVE_DAMP = 0.35, CARVE_POINTS = 256, CARVE_HOPELESS = 2;
  // The lean in steps (the ride's tightest is 2) at which a drawing may lean one step, and two: one step from a fifth
  // of the peak, so that he leans through most of a turn and is upright only between turns; two from a little over
  // half of it, so that he sinks and reaches through each turn's middle and not for a moment at its peak (judge 3's
  // correction 1: at 1.5 two steps showed 4 ticks a turn).
  const CARVE_LEAN_ONE = 0.4, CARVE_LEAN_TWO = 1.1;
  // The ticks over which he gathers speed from rest at a ride's start, and his lean with it.
  const CARVE_START = 24;
  // A flight's keys are at most this many ticks apart: its arc is within half a pixel of a line over four.
  const CARVE_AIR_KEYS = 4;
  // ManPose, every pose the man has.
  const POSES = [
    "stand", "walk", "run", "turn", "look", "gaze", "point", "wave", "light", "lantern", "fish", "cast", "bite", "land",
    "grill", "paddle", "surf", "brace", "slip", "tumble", "blown", "flail", "climb", "roll", "lie", "sleep", "sit",
    "pack", "yawn", "conjure", "pour", "cup", "sip", "carry", "hurry", "ski", "skiCarry", "hold", "lead", "skiBack",
    "ladder", "ladderCarry",
  ];
  const ENGINE_KINDS = [
    "sky", "sun", "moon", "stars", "aurora", "clouds", "weather", "sea", "beam", "fire", "smoke", "lights", "eventsBehind",
    "eventsFront",
  ];
  const THEME_KINDS = ["plates", "sprites", "man"];
  // The man's grid in scene pixels, SceneGrid.manScale, which the bake gives before this file runs: a place's x and
  // y are whole multiples of it.
  const MAN_GRID = globalThis.COZY_MAN_GRID;
  if (!Number.isInteger(MAN_GRID) || MAN_GRID < 1) throw new Error("cozy.js: the bake gives COZY_MAN_GRID, the man's grid");
  // The ground's events, which an events layer may leave out (EventsParams.groundEvents).
  const GROUND_EVENTS = ["flag", "maypole"];
  // "lit" holds while the lantern is on (asking, urgent or done, until it goes out).
  const FLAGS = ["day", "dark", "storm", "wet", "asleep", "aurora", "fullMoon", "compacting", "lit", "pouring", "always"];
  const EDGE_KINDS = ["walk", "hidden", "door", "script"];
  // What a step of a passage's script may give: he stays where he stands, in sight, in its own poses.
  const PASSAGE_STEP_KEYS = ["seconds", "pose", "frame", "facingRight", "show", "hide"];
  const SIGNALLED = ["catch", "grill"];
  const SUN_WHEN = ["day", "night", "low"];

  // Checking arguments.

  // A value as a message shows it, without running the theme's own code.
  function show(value) {
    if (typeof value === "string") return JSON.stringify(value.length > 60 ? value.slice(0, 60) + "…" : value);
    if (typeof value === "number" || typeof value === "boolean") return String(value);
    if (value === undefined) return "nothing";
    if (value === null) return "null";
    if (Array.isArray(value)) return "a list";
    return typeof value === "object" ? "an object" : "a " + typeof value;
  }

  function fail(where, message) {
    throw new Error(where + ": " + message);
  }

  function isObject(value) {
    return typeof value === "object" && value !== null && !Array.isArray(value);
  }

  // An object whose keys are all among `allowed`.
  function fields(value, allowed, where, what) {
    if (!isObject(value)) throw new TypeError(where + ": " + what + " is an object {" + allowed.join(", ") + "}, not " + show(value));
    for (const key of Object.keys(value)) {
      if (!allowed.includes(key)) fail(where, "unknown key " + show(key) + "; " + what + " has " + allowed.join(", "));
    }
    return value;
  }

  function number(value, where, what) {
    if (typeof value !== "number" || !Number.isFinite(value)) {
      throw new TypeError(where + ": " + what + " is a finite number, not " + show(value));
    }
    return value;
  }

  function within(value, low, high, where, what, unit) {
    number(value, where, what);
    if (value < low || value > high) fail(where, what + " is " + low + "..." + high + (unit || "") + ", not " + value);
    return value;
  }

  function whole(value, where, what) {
    number(value, where, what);
    if (!Number.isInteger(value)) fail(where, what + " is a whole number, not " + value);
    return value;
  }

  function wholeWithin(value, low, high, where, what) {
    whole(value, where, what);
    return within(value, low, high, where, what);
  }

  function text(value, where, what) {
    if (typeof value !== "string") throw new TypeError(where + ": " + what + " is a string, not " + show(value));
    return value;
  }

  function name(value, where, what) {
    text(value, where, what);
    if (value.length === 0) fail(where, what + " is not empty");
    return value;
  }

  function flag(value, where, what) {
    if (typeof value !== "boolean") throw new TypeError(where + ": " + what + " is true or false, not " + show(value));
    return value;
  }

  function list(value, low, high, where, what) {
    if (!Array.isArray(value)) throw new TypeError(where + ": " + what + " is a list, not " + show(value));
    if (value.length < low || value.length > high) fail(where, what + " has " + low + "..." + high + ", not " + value.length);
    return value;
  }

  function oneOf(value, choices, where, what) {
    if (!choices.includes(value)) fail(where, show(value) + " is not " + what + ": " + choices.join(", "));
    return value;
  }

  function pose(value, where) {
    return oneOf(value, POSES, where, "one of the man's poses");
  }

  function isHexColor(value) {
    if (typeof value !== "string" || value.length !== 7 || value[0] !== "#") return false;
    for (let k = 1; k < 7; k++) if (!"0123456789abcdefABCDEF".includes(value[k])) return false;
    return true;
  }

  function color(value, where) {
    if (!isHexColor(value)) fail(where, show(value) + " is not a colour \"#rrggbb\"");
    return value;
  }

  // Elevations −90...90, rising.
  function elevations(values, where) {
    values.forEach((elevation, k) => {
      within(elevation, -90, 90, where + " stop " + k, "an elevation");
      if (k > 0 && elevation <= values[k - 1]) fail(where + " stop " + k, elevation + " after " + values[k - 1] + ": stops go up by elevation");
    });
  }

  // An atom as StateCondition.parse reads it: a flag; a wind band whose number is written in decimal; at:<place>, which
  // holds while the man stands at the place in sight; by:<place>, which holds while he is at it in sight or taken out
  // of sight on a hidden step there (at: and by: are an item's or an engine layer's, never the routine's); or
  // tenths:<n>, while the window's context shows exactly n tenths, a whole number 0...10 in decimal; or laid:<n>, while
  // exactly n of the tenths' things stand laid out (an item's, a carried thing's or the routine's, never an engine
  // layer's), read the same way.
  function isAtom(atom) {
    if (typeof atom !== "string") return false;
    const body = atom.startsWith("not-") ? atom.slice(4) : atom;
    if (FLAGS.includes(body)) return true;
    if (body.startsWith("at:") || body.startsWith("by:")) return body.length > 3;
    if (body.startsWith("tenths:") || body.startsWith("laid:")) {
      const digits = body.slice(body.indexOf(":") + 1);
      if (digits.length < 1 || digits.length > 2) return false;
      for (const c of digits) if (!"0123456789".includes(c)) return false;
      return Number(digits) <= 10;
    }
    const colon = body.indexOf(":");
    if (colon < 0) return false;
    const head = body.slice(0, colon);
    const speed = body.slice(colon + 1);
    if (head !== "windAtLeast" && head !== "windBelow") return false;
    if (speed.length === 0) return false;
    for (const c of speed) if (!"0123456789.-+eE".includes(c)) return false;
    const value = Number(speed);
    return Number.isFinite(value) && value >= 0 && value <= 60;
  }

  // A condition: its atoms as strings, all of which must hold, in the doc's form {all: [...]}.
  function condition(value, where) {
    const atoms = typeof value === "string" ? [value] : value;
    if (!Array.isArray(atoms)) throw new TypeError(where + ": when is an atom or a list of atoms, not " + show(value));
    if (atoms.length > CAPS.atoms) fail(where, "a condition has at most " + CAPS.atoms + " atoms, not " + atoms.length);
    for (const atom of atoms) {
      if (!isAtom(atom)) {
        fail(where, show(atom) + " is not an atom: " + FLAGS.join(", ") +
          ", windAtLeast:<m/s> or windBelow:<m/s> (0...60, in decimal), at:<place>, by:<place>, tenths:<0...10> or laid:<0...10>, each perhaps after not-");
      }
    }
    return {all: atoms.slice()};
  }

  // An engine layer's condition, which is drawn without what the director has laid out: no laid:<n>.
  function engineCondition(value, where) {
    const out = condition(value, where);
    for (const atom of out.all) {
      if ((atom.startsWith("not-") ? atom.slice(4) : atom).startsWith("laid:")) fail(where, "an engine layer cannot ask what is laid out (" + atom + "); an item can");
    }
    return out;
  }

  // A map with no prototype, so any name is an own key.
  function dict() {
    return Object.create(null);
  }

  function has(map, key) {
    return Object.prototype.hasOwnProperty.call(map, key);
  }

  function round16(value) {
    return Math.round(value * 16) / 16;
  }

  // The UTF-8 bytes of JSON text, exactly whenever the text could reach the file cap: a text under a third
  // of the cap fits however it is spelled, so its length is given unwalked. A unit past ASCII is two or
  // three bytes, and a surrogate pair four; JSON.stringify escapes a lone surrogate as six ASCII units.
  function utf8Length(json) {
    if (json.length * 3 < CAPS.fileBytes) return json.length;
    let bytes = json.length;
    for (let k = 0; k < json.length; k++) {
      const c = json.charCodeAt(k);
      if (c < 0x80) continue;
      if (c < 0x800) {
        bytes += 1;
      } else if (c >= 0xd800 && c < 0xdc00 && k + 1 < json.length) {
        bytes += 2;  // the pair's two units are four bytes
        k += 1;
      } else {
        bytes += 2;
      }
    }
    return bytes;
  }

  // The scene file's text, as the bake writes it: compact JSON with no spaces, but each object in a list (a shape,
  // an item, a stop, a key, a step) on a line of its own, and each entry of a map whose entries are all objects (the
  // places, the plates, the flipbooks, the palettes) too, so that a change to the theme shows as a change to a few
  // lines. Values and keys are spelled as JSON.stringify spells them; what it leaves out (undefined, functions) is
  // left out.
  function docText(value) {
    const out = [];
    const skipped = (v) => v === undefined || typeof v === "function" || typeof v === "symbol";
    const put = (v) => {
      if (v !== null && typeof v === "object" && typeof v.toJSON === "function") v = v.toJSON();
      if (Array.isArray(v)) {
        out.push("[");
        v.forEach((e, k) => {
          if (k > 0) out.push(",");
          if (isObject(e)) out.push("\n");
          put(skipped(e) ? null : e);
        });
        out.push("]");
      } else if (isObject(v)) {
        const keys = Object.keys(v).filter((key) => !skipped(v[key]));
        const lines = keys.length > 0 && keys.every((key) => isObject(v[key]));
        out.push("{");
        keys.forEach((key, k) => {
          if (k > 0) out.push(",");
          if (lines) out.push("\n");
          out.push(JSON.stringify(key), ":");
          put(v[key]);
        });
        out.push("}");
      } else {
        out.push(JSON.stringify(v));
      }
    };
    put(value);
    return out.join("");
  }

  // Screens and shapes.

  // A halftone screen checked against the reader's rules, as a fresh object with its ramp's ends rounded.
  function screenOf(value, where) {
    fields(value, ["pitch", "angle", "level", "ramp"], where, "a screen");
    const screen = {
      pitch: within(value.pitch, CAPS.screenPitch[0], CAPS.screenPitch[1], where, "a screen's pitch", " scene pixels"),
      angle: within(value.angle, -90, 90, where, "a screen's angle", " degrees"),
      level: within(value.level, 0, 1, where, "a screen's level"),
    };
    if (value.ramp !== undefined) {
      const raw = fields(value.ramp, ["x0", "y0", "x1", "y1", "to"], where, "a ramp");
      const ramp = {};
      for (const key of ["x0", "y0", "x1", "y1"]) {
        ramp[key] = round16(within(raw[key], -CAPS.coordinate, CAPS.coordinate, where, "a ramp's " + key, " scene pixels"));
      }
      ramp.to = within(raw.to, 0, 1, where, "a ramp's to, a level");
      if (ramp.x0 === ramp.x1 && ramp.y0 === ramp.y1) fail(where, "a ramp from a point to itself has no direction");
      screen.ramp = ramp;
    }
    return Object.freeze(screen);
  }

  // The shapes of one plate or one flipbook frame, `owner` naming it in messages, and the calls that add
  // to them. `tally` holds the room left in the doc's shapes and takes what a call adds. A call checks
  // every shape it makes before it adds any, so a call that throws adds nothing. A frame is closed once
  // its draw returns, and its calls then throw.
  function shapeList(owner, palette, colors, width, height, cap, tally) {
    const shapes = [];
    // A plate's shapes' rows, one chain a shape in the shapes' order; a frame's shapes have none.
    const chains = owner.startsWith("plate") ? [] : null;
    const what = owner.startsWith("plate") ? "a plate" : "a frame";
    let closed = false;

    // Checks the shapes one call makes and adds them all, or throws and adds none. On a plate each shape gets the
    // chain of the call that made it, or its chain in `repeated` (a mirror's copies, their originals').
    function putAll(made, call, repeated) {
      const where = owner + ", " + call;
      if (closed) fail(where, owner + "'s draw has returned; use its f only inside the draw");
      if (shapes.length + made.length > cap) {
        fail(owner, what + " has at most " + cap + " shapes; " + call + " would make it " + (shapes.length + made.length));
      }
      if (made.length > tally.room()) fail(where, "the doc's shapes, plates and frames together, pass " + CAPS.shapes + " here");
      for (const shape of made) check(shape, where);
      if (chains !== null) {
        const chain = repeated === undefined ? chainHere() : null;
        for (let k = 0; k < made.length; k++) chains.push(repeated === undefined ? chain : repeated[k]);
      }
      for (const shape of made) shapes.push(shape);
      tally.take(made.length);
    }

    function put(shape, call) {
      putAll([shape], call);
    }

    function check(shape, where) {
      if (!Number.isInteger(shape.ink) || shape.ink < 1 || shape.ink > colors) {
        fail(where, "ink " + show(shape.ink) + " is not one of palette " + show(palette) + "'s colours, 1..." + colors);
      }
      if (shape.screen !== undefined) shape.screen = screenOf(shape.screen, where);
      const box = width + " × " + height;
      const inside = (x0, y0, x1, y1) => x0 >= 0 && y0 >= 0 && x1 <= width && y1 <= height;
      const outside = shape.kind + " reaches outside its " + box + " box";
      switch (shape.kind) {
        case "ellipse":
          if (!(shape.rx > 0) || !(shape.ry > 0)) fail(where, "a radius is more than 0, not " + (shape.rx > 0 ? shape.ry : shape.rx));
          if (!inside(shape.cx - shape.rx, shape.cy - shape.ry, shape.cx + shape.rx, shape.cy + shape.ry)) fail(where, outside);
          break;
        case "box":
          if (!(shape.w > 0) || !(shape.h > 0)) fail(where, "a width and a height are more than 0, not " + shape.w + " × " + shape.h);
          if (!inside(shape.x, shape.y, shape.x + shape.w, shape.y + shape.h)) fail(where, outside);
          break;
        case "taper": {
          if (shape.topWidth < 0 || shape.bottomWidth < 0) fail(where, "a width is at least 0");
          if (shape.topWidth === 0 && shape.bottomWidth === 0) fail(where, "a taper needs a width at its top or bottom");
          if (!(shape.bottom > shape.top)) fail(where, "the bottom " + shape.bottom + " is not below the top " + shape.top);
          const half = Math.max(shape.topWidth, shape.bottomWidth) / 2;
          if (!inside(shape.cx - half, shape.top, shape.cx + half, shape.bottom)) fail(where, outside);
          break;
        }
        case "poly":
          shape.points.forEach(([x, y], k) => {
            if (!inside(x, y, x, y)) fail(where, "point " + k + " (" + x + ", " + y + ") " + outside);
          });
          break;
        case "line": {
          if (shape.width < CAPS.lineWidth[0] || shape.width > CAPS.lineWidth[1]) {
            fail(where, "a line is 1...64 scene pixels wide, not " + shape.width);
          }
          const r = shape.width / 2;
          const ends = [Math.min(shape.x0, shape.x1) - r, Math.min(shape.y0, shape.y1) - r, Math.max(shape.x0, shape.x1) + r, Math.max(shape.y0, shape.y1) + r];
          if (!inside(...ends)) fail(where, outside + ", its ends grown by half its width");
          break;
        }
      }
    }

    // The numbers of one call, rounded to 1/16 scene pixel.
    function coordinates(values, names, where) {
      return values.map((value, k) => round16(number(value, where, names[k])));
    }

    function screened(shape, s) {
      if (s !== undefined) shape.screen = s;
      return shape;
    }

    const api = {
      // A box over the whole plate or frame.
      fill(i, s) {
        api.box(0, 0, width, height, i, s);
      },
      box(x, y, w, h, i, s) {
        const [rx, ry, rw, rh] = coordinates([x, y, w, h], ["x", "y", "w", "h"], owner + ", box");
        put(screened({kind: "box", ink: i, x: rx, y: ry, w: rw, h: rh}, s), "box");
      },
      ellipse(cx, cy, rx, ry, i, s) {
        const [x, y, a, b] = coordinates([cx, cy, rx, ry], ["cx", "cy", "rx", "ry"], owner + ", ellipse");
        put(screened({kind: "ellipse", ink: i, cx: x, cy: y, rx: a, ry: b}, s), "ellipse");
      },
      // A quad with level top and bottom edges centred on `cx`.
      taper(cx, top, bottom, topWidth, bottomWidth, i, s) {
        const names = ["cx", "top", "bottom", "topWidth", "bottomWidth"];
        const [x, t, b, tw, bw] = coordinates([cx, top, bottom, topWidth, bottomWidth], names, owner + ", taper");
        put(screened({kind: "taper", ink: i, cx: x, top: t, bottom: b, topWidth: tw, bottomWidth: bw}, s), "taper");
      },
      // A closed polygon of 3...64 points [x, y], filled by the nonzero rule.
      poly(points, i, s) {
        const where = owner + ", poly";
        if (!Array.isArray(points)) throw new TypeError(where + ": points are a list of [x, y], not " + show(points));
        if (points.length < 3 || points.length > CAPS.polygonPoints) {
          fail(where, "a polygon has 3..." + CAPS.polygonPoints + " points, not " + points.length);
        }
        const rounded = points.map((point, k) => {
          if (!Array.isArray(point) || point.length !== 2) fail(where, "point " + k + " is two numbers, [x, y]");
          return coordinates(point, ["point " + k + "'s x", "point " + k + "'s y"], where);
        });
        put(screened({kind: "poly", ink: i, points: rounded}, s), "poly");
      },
      // A straight stroke with round ends, 1...64 scene pixels wide; it takes no screen.
      line(x0, y0, x1, y1, width, i, s) {
        const where = owner + ", line";
        if (s !== undefined) fail(where, "a line takes no screen");
        const [a, b, c, d, w] = coordinates([x0, y0, x1, y1, width], ["x0", "y0", "x1", "y1", "width"], where);
        put({kind: "line", ink: i, x0: a, y0: b, x1: c, y1: d, width: w}, "line");
      },
      // Boxes of `band` rows in turn, one ink after another, from the top; the last may be shorter.
      stripes(x, y, w, h, inks, band) {
        const where = owner + ", stripes";
        const [rx, ry, rw, rh, rb] = coordinates([x, y, w, h, band], ["x", "y", "w", "h", "band"], where);
        if (!Array.isArray(inks) || inks.length === 0) throw new TypeError(where + ": inks are a list of one or more, not " + show(inks));
        if (!(rw > 0 && rh > 0 && rb > 0)) fail(where, "w, h and band are more than 0");
        // Counted first, so a band too thin for the cap is refused before its boxes are made.
        const count = Math.ceil(rh / rb);
        if (shapes.length + count > cap) fail(owner, what + " has at most " + cap + " shapes; stripes would make it " + (shapes.length + count));
        const made = [];
        for (let top = ry, k = 0; top < ry + rh; top += rb, k++) {
          made.push({kind: "box", ink: inks[k % inks.length], x: rx, y: top, w: rw, h: Math.min(rb, ry + rh - top)});
        }
        putAll(made, "stripes");
      },
      // Appends every shape so far mirrored about x = width / 2, a screen's angle and ramp with it.
      mirror() {
        const flip = (x) => width - x;
        const made = [];
        for (const shape of shapes) {
          let copy;
          switch (shape.kind) {
            case "box": copy = {kind: "box", ink: shape.ink, x: width - shape.x - shape.w, y: shape.y, w: shape.w, h: shape.h}; break;
            case "ellipse": copy = {...shape, cx: flip(shape.cx)}; break;
            case "taper": copy = {...shape, cx: flip(shape.cx)}; break;
            case "poly": copy = {...shape, points: shape.points.map(([x, y]) => [flip(x), y])}; break;
            case "line": copy = {...shape, x0: flip(shape.x0), x1: flip(shape.x1)}; break;
          }
          if (shape.screen !== undefined) {
            const screen = {...shape.screen, angle: shape.screen.angle === 0 ? 0 : -shape.screen.angle};
            if (shape.screen.ramp !== undefined) {
              const ramp = shape.screen.ramp;
              screen.ramp = {x0: flip(ramp.x0), y0: ramp.y0, x1: flip(ramp.x1), y1: ramp.y1, to: ramp.to};
            }
            copy.screen = screen;
          }
          made.push(copy);
        }
        putAll(made, "mirror", chains === null ? undefined : chains.slice());
      },
      // The shapes so far.
      count() {
        return shapes.length;
      },
    };
    return {shapes, chains, api: Object.freeze(api), close: () => { closed = true; }};
  }

  // The theme.

  function theme(options) {
    const where = "cozy.theme";
    fields(options, ["name", "title", "author", "version", "license", "horizon", "unit"], where, "a theme");
    const doc = {
      format: 1,
      name: name(options.name, where, "name"),
      title: text(options.title, where, "title"),
      author: text(options.author, where, "author"),
      version: text(options.version, where, "version"),
      license: text(options.license, where, "license"),
      horizon: within(options.horizon, 0.2, 0.6, where, "the horizon, the share of the height below it"),
    };
    // The sky's unit in scene pixels, which the engine's layers are measured in; left out, solar-clawd's own
    // from the window's height.
    if (options.unit !== undefined) {
      doc.unit = within(options.unit, 4, 64, where, "the sky's unit", " scene pixels");
    }
    Object.assign(doc, {
      rim: null,
      palettes: dict(), plates: dict(), sprites: dict(), places: dict(), paths: [], tracks: dict(), schedules: [],
      routine: null, alarm: null, scripts: dict(), layers: [], inputs: [],
    });
    const colors = dict();  // each palette's colour count
    // Each thing's rows, given by cozy.rows(): kept per theme, so the rows are those of the theme built last.
    const thingRows = {things: dict(), plateShapes: dict()};
    rows = thingRows;
    // The doc's shapes, frames and items so far. Like every name and id, a count is added only when the
    // call that adds it has passed all its checks, so a call that throws leaves nothing behind.
    const totals = {shapes: 0, frames: 0, items: 0};
    const itemIds = new Set();
    const scheduleKinds = new Set();
    // The flipbook whose draw is running, if one is: a draw makes no other flipbook.
    let drawing = null;

    // A name not yet used in `map`, which holds at most `cap` `things`; the call adds it when it is done.
    function fresh(map, key, things, cap, where, what) {
      name(key, where, what + "'s name");
      if (has(map, key)) fail(where, "there is already " + what + " " + show(key));
      if (Object.keys(map).length >= cap) fail(where, "a doc has at most " + cap + " " + things);
      return key;
    }

    // Shapes added straight to the doc's count, as a plate's calls add them.
    const doctally = {
      room: () => CAPS.shapes - totals.shapes,
      take: (n) => { totals.shapes += n; },
    };

    function palette(paletteName, where) {
      name(paletteName, where, "the palette");
      if (!has(colors, paletteName)) fail(where, "no palette " + show(paletteName) + "; make it with t.palette first");
      return colors[paletteName];
    }

    const t = {
      // The glyph rim by the sun's elevation: [[elevation, alpha], …], rising.
      rim(stops) {
        const where = "t.rim";
        if (doc.rim !== null) fail(where, "the rim is given once");
        list(stops, 1, CAPS.paletteStops, where, "the rim's stops");
        const rim = stops.map((stop, k) => {
          const at = where + " stop " + k;
          if (!Array.isArray(stop) || stop.length !== 2) fail(at, "a stop is [elevation, alpha]");
          return {elevation: number(stop[0], at, "an elevation"), alpha: within(stop[1], 0, 1, at, "an alpha")};
        });
        elevations(rim.map((stop) => stop.elevation), where);
        doc.rim = rim;
      },

      // A palette by the sun's elevation: [[elevation, ["#rrggbb", …]], …], every stop with as many colours.
      palette(paletteName, stops) {
        const chain = chainHere();
        const where = "t.palette(" + show(paletteName) + ")";
        fresh(doc.palettes, paletteName, "palettes", CAPS.palettes, where, "a palette");
        list(stops, 1, CAPS.paletteStops, where, "a palette's stops");
        const out = stops.map((stop, k) => {
          const at = where + " stop " + k;
          if (!Array.isArray(stop) || stop.length !== 2) fail(at, "a stop is [elevation, [\"#rrggbb\", …]]");
          list(stop[1], 1, CAPS.colors, at, "a stop's colours");
          if (k > 0 && stop[1].length !== stops[0][1].length) {
            fail(at, stop[1].length + " colours where the first stop has " + stops[0][1].length + ": every stop has as many");
          }
          return {elevation: number(stop[0], at, "an elevation"), colors: stop[1].map((c, n) => color(c, at + " colour " + (n + 1)))};
        });
        elevations(out.map((stop) => stop.elevation), where);
        doc.palettes[paletteName] = {stops: out};
        thingRows.things["palette:" + paletteName] = chain;
        colors[paletteName] = out[0].colors.length;
      },

      // A plate of `width` × `height` scene pixels in `paletteName`'s inks; its calls add shapes.
      plate(plateName, paletteName, width, height) {
        const chain = chainHere();
        const where = "t.plate(" + show(plateName) + ")";
        fresh(doc.plates, plateName, "plates", CAPS.plates, where, "a plate");
        const count = palette(paletteName, where);
        wholeWithin(width, 1, CAPS.plateSide, where, "a width");
        wholeWithin(height, 1, CAPS.plateSide, where, "a height");
        const built = shapeList("plate " + show(plateName), paletteName, count, width, height, CAPS.shapesPerPlate, doctally);
        doc.plates[plateName] = {palette: paletteName, width, height, shapes: built.shapes};
        thingRows.things["plate:" + plateName] = chain;
        thingRows.plateShapes[plateName] = built.chains;
        return built.api;
      },

      // A flipbook of `count` frames of `w` × `h` scene pixels; draw(k, f) gives frame k its shapes with a
      // plate's calls. `options`: {fps, boil, hold}, fps at most 24; hold keeps the last frame instead of looping. A flipbook may play up to a minute of frames at 24 a
      // second and store up to 128 drawings: frames that draw the same shapes are stored once and played through
      // `play`, and only the drawings count toward the doc's frames [R50].
      flipbook(bookName, paletteName, w, h, count, draw, options) {
        const chain = chainHere();
        const where = "t.flipbook(" + show(bookName) + ")";
        const owner = "flipbook " + show(bookName);
        if (drawing !== null) fail(where, "called inside " + drawing + "'s draw; make flipbooks one after another");
        fresh(doc.sprites, bookName, "flipbooks", CAPS.sprites, where, "a flipbook");
        const inks = palette(paletteName, where);
        wholeWithin(w, 1, CAPS.frameSide, where, "a width");
        wholeWithin(h, 1, CAPS.frameSide, where, "a height");
        whole(count, owner, "a frame count");
        if (count < 1 || count > CAPS.playPerFlipbook) fail(owner, "a flipbook plays 1..." + CAPS.playPerFlipbook + " frames, not " + count);
        if (typeof draw !== "function") throw new TypeError(where + ": draw is a function (k, f) => …, not " + show(draw));
        fields(options, ["fps", "boil", "hold"], where, "a flipbook's options");
        const fps = number(options.fps, where, "fps");
        if (!(fps > 0 && fps <= CAPS.fps)) fail(where, "fps is more than 0 and at most " + CAPS.fps + ", one frame a tick, not " + fps);
        const boil = options.boil === undefined ? false : flag(options.boil, where, "boil");
        // Held on its last frame once its frames have played, instead of looping: for what a script shows once and
        // leaves shown (Lighthouse's wave, the UFO's beam switching on).
        const hold = options.hold === undefined ? false : flag(options.hold, where, "hold");
        // The drawings' shapes are counted here until every frame is drawn, then added to the doc's; a frame that
        // draws an earlier frame's shapes gives its count back, as it is stored once.
        let pending = 0;
        const tally = {
          room: () => CAPS.shapes - totals.shapes - pending,
          take: (n) => { pending += n; },
        };
        const frames = [], play = [], seen = new Map();
        drawing = owner;
        try {
          for (let k = 0; k < count; k++) {
            const frame = shapeList(owner + " frame " + k, paletteName, inks, w, h, CAPS.shapesPerFrame, tally);
            try {
              draw(k, frame.api);
            } finally {
              frame.close();
            }
            const key = JSON.stringify(frame.shapes);
            let index = seen.get(key);
            if (index === undefined) {
              index = frames.length;
              if (index >= CAPS.framesPerFlipbook) fail(owner, "a flipbook stores 1..." + CAPS.framesPerFlipbook + " drawings; frame " + k + " is drawing " + (index + 1));
              seen.set(key, index);
              frames.push(frame.shapes);
            } else {
              pending -= frame.shapes.length;
            }
            play.push(index);
          }
        } finally {
          drawing = null;
        }
        if (totals.frames + frames.length > CAPS.frames) fail(owner, "the doc's frames pass " + CAPS.frames + " here");
        totals.shapes += pending;
        totals.frames += frames.length;
        const book = {palette: paletteName, width: w, height: h, frames, fps, boil};
        if (hold) book.hold = true;
        if (frames.length < count) book.play = play;
        doc.sprites[bookName] = book;
        thingRows.things["flipbook:" + bookName] = chain;
      },

      // A place in scene pixels above the horizon row, x and y on the man's grid (whole multiples of
      // MAN_GRID), x from the left edge or, with fromRight, from the right.
      place(placeName, at) {
        const chain = chainHere();
        const where = "t.place(" + show(placeName) + ")";
        fresh(doc.places, placeName, "places", CAPS.places, where, "a place");
        if (placeName === CARRIED_PLACE) fail(where, CARRIED_WORDS.name);
        fields(at, ["x", "y", "fromRight"], where, "a place");
        const anchor = anchorOf(at, where);
        for (const axis of ["x", "y"]) {
          if (anchor[axis] % MAN_GRID !== 0) {
            fail(where, axis + " " + anchor[axis] + " is off the man's grid; places lie on whole multiples of " + MAN_GRID);
          }
        }
        doc.places[placeName] = anchor;
        thingRows.things["place:" + placeName] = chain;
      },

      // An edge of the man's graph: a walk is as long as its line; a hidden or a door edge takes `seconds`, a door
      // edge at least 2, its door's swing. A door edge's door is at `from`, its first place.
      //
      // A hidden or a door edge may carry a way at each end, `ways: {from: way, to: way}`: the short movement that takes
      // him into or out of the place, seen through a clip. A way is `{out, into, clip: {x, y, width, height}}`: `out`
      // keys {t, dx, dy, pose, facingRight, open} from outside the clip (t 0) to the place's point (dx 0, dy 0), `into`
      // the other way (left out, `out` is played backwards), the clip a rectangle from the point, his left edge and
      // his feet's row, y down the screen. t.arc makes the keys of a rise or a fall.
      //
      // A way with `sight: true` stays in sight, as a ladder does: it is the one way of a hidden edge and lasts all the
      // edge's seconds, and its far key (the first of `out`, the last of `into`) lies on the other place's point, not
      // outside the clip, so he is seen all along the edge. The two places are anchored from the same side.
      //
      // A script edge is a passage from a place on the ground, its foot (`from`), to the place he rests at, its nest
      // (`to`), at the same anchor: its fourth argument names the scripts it plays, {into, out, outQuick}, `into` going
      // in, `out` coming out and `outQuick`, when given, coming out when the alarm calls him, and there is no fifth.
      // Each is a script of its own, which nothing else starts, of steps {seconds, pose, frame, facingRight, show, hide}
      // that last at most 1.5 s together; the nest is reached by its passage alone. Since a path may be declared before
      // its scripts, t.doc() holds it to them.
      path(from, to, kind, seconds, ways) {
        const chain = chainHere();
        const where = "t.path(" + show(from) + ", " + show(to) + ")";
        if (doc.paths.length >= CAPS.paths) fail(where, "a doc has at most " + CAPS.paths + " paths");
        name(from, where, "from");
        name(to, where, "to");
        if (from === to) fail(where, "an edge from " + from + " to itself");
        oneOf(kind, EDGE_KINDS, where, "an edge kind");
        const edge = {from, to, kind};
        if (kind === "walk") {
          if (seconds !== undefined) fail(where, "a walk edge is as long as its line and takes no seconds");
        } else if (kind === "script") {
          const scripts = seconds;
          if (ways !== undefined) fail(where, "a script edge takes its scripts, {into, out, outQuick}, and nothing after them");
          fields(scripts, ["into", "out", "outQuick"], where, "a script edge's scripts");
          if (scripts.into === undefined || scripts.out === undefined) {
            fail(where, "a script edge names the script that takes him in, into, and the one that takes him out, out");
          }
          edge.scripts = {into: name(scripts.into, where, "into"), out: name(scripts.out, where, "out")};
          if (scripts.outQuick !== undefined) edge.scripts.outQuick = name(scripts.outQuick, where, "outQuick");
        } else {
          if (seconds === undefined) fail(where, "a " + kind + " edge takes the seconds it hides the man");
          number(seconds, where, "seconds");
          if (!(seconds > 0 && seconds <= CAPS.stepSeconds)) fail(where, "seconds are more than 0 and at most " + CAPS.stepSeconds + ", not " + seconds);
          if (kind === "door" && seconds < CAPS.doorSeconds) {
            fail(where, "a door edge takes at least " + CAPS.doorSeconds + " s, its door's swing, not " + seconds);
          }
          edge.seconds = seconds;
        }
        if (ways !== undefined && kind !== "script") {
          if (kind === "walk") fail(where, "a walk edge has no ways: a way is at the end of a hidden or a door edge");
          fields(ways, ["from", "to"], where, "ways");
          const made = {};
          if (ways.from !== undefined) made.from = wayOf(ways.from, where + " the way at " + from, where);
          if (ways.to !== undefined) made.to = wayOf(ways.to, where + " the way at " + to, where);
          const sighted = [made.from, made.to].find((way) => way !== undefined && way.sight);
          if (sighted !== undefined) {
            // A way in sight: the hidden edge's one way, lasting all its seconds both ways; where its far key lies
            // is held with the places, in t.doc().
            if (kind !== "hidden") fail(where, "a " + kind + " edge: a way in sight is on a hidden edge");
            if (made.from !== undefined && made.to !== undefined) fail(where, "a way in sight is the edge's one way; it has one at each end");
            const end = made.from !== undefined ? from : to;
            for (const [what, keys] of [["out", sighted.out], ["into", sighted.into || sighted.out]]) {
              const took = keys[keys.length - 1].t;
              if (Math.abs(took - seconds) > 1e-6) {
                fail(where, "the way at " + end + ": a way in sight lasts all the edge's " + seconds + " s, and its " + what + " takes " + took + " s");
              }
            }
            edge.ways = made;
            thingRows.things["path:" + doc.paths.length] = chain;
            doc.paths.push(edge);
            return;
          }
          // He leaves by one way and arrives by the other, and is out of sight for the rest of the edge.
          // A door edge's first place without a way has its doorway instead: he stands in it for the first second going
          // in, and steps into it for the last 0.4 s coming out (the walker's door swing).
          const doorway = {from: kind === "door" ? DOORWAY_IN : 0, to: 0};
          const doorwayBack = {from: kind === "door" ? DOORWAY_OUT : 0, to: 0};
          const goes = [["from", "to"], ["to", "from"]];
          for (const [start, end] of goes) {
            const took = (made[start] ? made[start].into ? made[start].into[made[start].into.length - 1].t : made[start].out[made[start].out.length - 1].t : doorway[start])
              + (made[end] ? made[end].out[made[end].out.length - 1].t : doorwayBack[end]);
            if (took > seconds - WAY_HIDDEN + 1e-6) {
              fail(where, "the edge takes " + seconds + " s but its ways take " + took + " s going from " + (start === "from" ? from : to) + " to " + (start === "from" ? to : from) +
                "; he is out of sight at least " + WAY_HIDDEN + " s");
            }
          }
          edge.ways = made;
        }
        thingRows.things["path:" + doc.paths.length] = chain;
        doc.paths.push(edge);
      },

      // The keys of a rise ("out", the default: it slows, its last step 0.3 of its first) or a fall ("in": it starts from
      // rest, its steps growing 1, 2, 3 …) from [dx, dy] to [dx, dy] in `seconds`, a key a tick from `t0`; `pose`
      // (walk), `facingRight` and `open` (0) are the keys'. No step passes 12 pt, so it fails when the seconds are too
      // short for the distance. Steps rounded to whole points that pass 12 are held to it and the rest taken by the later
      // ticks of a rise, the earlier ticks of a fall.
      arc(options) {
        const where = "t.arc()";
        fields(options, ["from", "to", "seconds", "t0", "pose", "facingRight", "open", "ease"], where, "an arc");
        const point = (value, what) => {
          list(value, 2, 2, where, what);
          return [wholeWithin(value[0], -CAPS.coordinate, CAPS.coordinate, where, what + " dx"),
            wholeWithin(value[1], -CAPS.coordinate, CAPS.coordinate, where, what + " dy")];
        };
        const start = point(options.from, "from");
        const end = point(options.to, "to");
        const ease = options.ease === undefined ? "out" : oneOf(options.ease, ["out", "in"], where, "an ease");
        const ticks = number(options.seconds, where, "seconds") * 24;
        if (!(ticks >= 1) || Math.abs(ticks - Math.round(ticks)) > 1e-6) fail(where, "seconds are a whole number of ticks, 24 a second, at least 1, not " + options.seconds);
        const n = Math.round(ticks);
        const t0 = options.t0 === undefined ? 0 : number(options.t0, where, "t0");
        if (Math.abs(t0 * 24 - Math.round(t0 * 24)) > 1e-6 || t0 < 0) fail(where, "t0 is a whole number of ticks from 0, not " + t0);
        const posed = options.pose === undefined ? "walk" : pose(options.pose, where);
        const facing = flag(options.facingRight, where, "facingRight");
        const open = options.open === undefined ? 0 : within(options.open, 0, 1, where, "open");
        const weights = [];
        for (let k = 1; k <= n; k++) weights.push(ease === "in" ? k : n === 1 ? 1 : 1 - (1 - ARC_TAIL) * (k - 1) / (n - 1));
        const sum = weights.reduce((a, b) => a + b, 0);
        const distance = Math.hypot(end[0] - start[0], end[1] - start[1]);
        const strongest = Math.max(...weights);
        if (distance * strongest / sum > WAY_STEP + 1e-9) {
          let need = n;
          while (true) {
            need++;
            const w = [];
            for (let k = 1; k <= need; k++) w.push(ease === "in" ? k : 1 - (1 - ARC_TAIL) * (k - 1) / (need - 1));
            if (distance * Math.max(...w) / w.reduce((a, b) => a + b, 0) <= WAY_STEP + 1e-9) break;
          }
          fail(where, "a " + ease + " arc of " + Math.round(distance * 100) / 100 + " pt needs at least " + need + " ticks, not " + n + ": no step passes " + WAY_STEP + " pt");
        }
        // Where each tick ends, on the line, rounded to whole points.
        const spots = [start];
        let run = 0;
        for (let k = 1; k <= n; k++) {
          run += weights[k - 1];
          spots.push(k === n ? end : [Math.round(start[0] + (end[0] - start[0]) * run / sum), Math.round(start[1] + (end[1] - start[1]) * run / sum)]);
        }
        const held = (a, b) => {
          const dx = b[0] - a[0], dy = b[1] - a[1], size = Math.hypot(dx, dy);
          return size <= WAY_STEP + 1e-9 ? [dx, dy] : [Math.trunc(dx * WAY_STEP / size), Math.trunc(dy * WAY_STEP / size)];
        };
        if (ease === "out") {
          for (let k = 1; k < n; k++) {
            const d = held(spots[k - 1], spots[k]);
            spots[k] = [spots[k - 1][0] + d[0], spots[k - 1][1] + d[1]];
          }
        } else {
          for (let k = n - 1; k >= 1; k--) {
            const d = held(spots[k + 1], spots[k]);
            spots[k] = [spots[k + 1][0] + d[0], spots[k + 1][1] + d[1]];
          }
        }
        const keys = [];
        for (let k = 0; k <= n; k++) {
          if (k > 0 && Math.hypot(spots[k][0] - spots[k - 1][0], spots[k][1] - spots[k - 1][1]) > WAY_STEP + 1e-9) {
            fail(where, "the arc cannot be held to " + WAY_STEP + " pt a tick in " + n + " ticks; give it more seconds");
          }
          keys.push({t: (Math.round(t0 * 24) + k) / 24, dx: spots[k][0], dy: spots[k][1], pose: posed, facingRight: facing, open});
        }
        return keys;
      },

      // A smooth ride baked from control points, onto the rigid track `trackName`: {places, points, table, t0,
      // facingRight, pose, hold, ahead}. `places` are the theme's places a key may name, {name: [L, y]} as the points
      // lie (L from the window's right edge, y up from the horizon); each key names the nearest whose offset is within
      // ±64, and it fails when none is; the first point lies on a place, within a pixel and with no lift, since a ride
      // begins at its first key's place. `points` are {at: [L, y], lift, frame, mark, straight}: the curve is a
      // centripetal Catmull–Rom through each point's [L, y + lift] (Yuksel, Schaefer & Keyser 2011, in the tangent form
      // of three.js's CatmullRomCurve3, MIT), its ends extended by reflection, a stretch from a point with `straight` a
      // line. The ride's spots go along the curve exactly one point a tick on the larger axis, each the first point
      // at which the curve leaves the square round the one before, so they pass through every point. His drawing is
      // the entry of `table` ({frame, heading, lean}, cozy.headings(pose)) nearest the curve's heading on the screen
      // and its lean, the signed v²κ `ahead` ticks on, damped and quantized at a fifth and 0.55 of the ride's peak (over
      // his first CARVE_START ticks he gathers speed from rest, and the lean with it); facing left the entry at
      // (−heading, −lean), so he leans into the turn on screen either way. A drawing never leans against the lean
      // wanted, and leans two steps only where that is 1.1 of them or more. The lean changes a step at a time: a
      // drawing begins only within one step of the lean of the one before (a point's frame counts as upright), so he
      // goes 0, 1, 2, 1, 0 and never from upright to two steps or back on one tick; a lean begun from upright is wanted
      // for `again` ticks or is not begun, and a step of lean holds through a gap of upright of `again` ticks or fewer
      // that the same lean follows. A drawing is held at least `hold`
      // ticks, and a drawing he left comes again only `again` ticks after (default 12), the one between held instead;
      // neither outranks the lean's side. A point's `frame` holds from it to the next point instead, and a drawing
      // that would show for less than `hold` ticks before it does not start. The keys are on spots: one where the
      // drawing changes, and else as far apart as a span can be whose ticks are as many as its larger axis's points
      // and whose line is within half a point of the curve on its smaller axis at every tick. His feet are that line
      // rounded as Track.spot rounds it, so they move exactly one point a tick in the app too. t0 (whole ticks) has him
      // wait at the first point first. Returns {seconds, the ride's last key's time; feet, [L, y, lift] a tick from
      // t0, y on the ground under the lift; frames, the frame of the pose his keys show a tick from t0, so a theme can
      // time what answers his lean (the snow a turn throws); marks, {mark: the tick at its point}}. It knows nothing of
      // skis beyond the table, so a surf, a sled or a boat can ride it too.
      carve(trackName, options) {
        const where = "t.carve(" + show(trackName) + ")";
        name(trackName, where, "a track's name");
        fields(options, ["places", "points", "table", "t0", "facingRight", "pose", "hold", "ahead", "again"], where, "a carve");
        const spot = (value, what) => {
          list(value, 2, 2, where, what);
          return [wholeWithin(value[0], -CAPS.coordinate, CAPS.coordinate, where, what + " L"),
            wholeWithin(value[1], -CAPS.coordinate, CAPS.coordinate, where, what + " y")];
        };
        if (!isObject(options.places)) fail(where, "places are an object {name: [L, y]}, not " + show(options.places));
        const places = Object.keys(options.places).map((n) => ({name: name(n, where, "a place"), at: spot(options.places[n], "the place " + n)}));
        if (places.length === 0) fail(where, "a carve names at least one place");
        const posed = pose(options.pose, where);
        const facing = flag(options.facingRight, where, "facingRight");
        const ticksOf = (value, what, low, high) => {
          const ticks = number(value, where, what) * 24;
          if (Math.abs(ticks - Math.round(ticks)) > 1e-6) fail(where, what + " is a whole number of ticks, 24 a second, not " + value);
          return wholeWithin(Math.round(ticks), low, high, where, what + " in ticks");
        };
        const t0 = options.t0 === undefined ? 0 : ticksOf(options.t0, "t0", 0, CAPS.trackLoop * 24);
        const hold = options.hold === undefined ? CARVE_HOLD : wholeWithin(options.hold, 1, 48, where, "hold");
        const ahead = options.ahead === undefined ? CARVE_AHEAD : wholeWithin(options.ahead, 0, 48, where, "ahead");
        const again = options.again === undefined ? CARVE_AGAIN : wholeWithin(options.again, 0, 96, where, "again");
        list(options.table, 1, 256, where, "a carve's table");
        const table = options.table.map((entry, k) => {
          const at = where + " table entry " + k;
          fields(entry, ["frame", "heading", "lean"], at, "a table entry");
          return {frame: heldFrame(entry.frame, posed, at, "a table entry"), heading: number(entry.heading, at, "a heading"), lean: number(entry.lean, at, "a lean")};
        });
        list(options.points, 2, CARVE_POINTS, where, "a carve's points");
        // A point's flight: {to: [L, y], ticks, top, drop, frames: [[tick, frame], …]}; and how far the ground has
        // fallen away at the flights so far.
        let dropped = 0;
        const flight = (fly, at, point) => {
          fields(fly, ["to", "ticks", "top", "drop", "frames"], at, "a flight");
          const ticks = wholeWithin(fly.ticks, 1, CAPS.airSeconds * 24, at, "a flight's ticks");
          const out = {
            to: spot(fly.to, "a flight's to"), ticks,
            top: wholeWithin(fly.top, 0, CAPS.airHeight, at, "a flight's top"),
            drop: wholeWithin(fly.drop, 0, CAPS.airHeight, at, "a flight's drop"), frames: [],
          };
          if (fly.frames !== undefined) {
            list(fly.frames, 1, ticks, at, "a flight's frames");
            out.frames = fly.frames.map((entry, i) => {
              list(entry, 2, 2, at, "a flight's frame [tick, frame]");
              const tick = wholeWithin(entry[0], 0, ticks - 1, at, "a flight frame's tick");
              if (i > 0 && tick <= fly.frames[i - 1][0]) fail(at, "a flight's frames go up in tick");
              return [tick, heldFrame(entry[1], posed, at, "a flight's frame")];
            });
          }
          if (point.lift !== 0) fail(at, "a flight takes off from the ground: its point has no lift");
          if (out.drop > 0 && ticks < 2) fail(at, "a flight off an edge needs 2 ticks at least, one in the air over the ground that fell away and the landing: more ticks, or no drop");
          dropped += out.drop;
          if (dropped > CAPS.airHeight) fail(at, "the ground falls away under him by " + dropped + " in all at this ride's flights, more than " + CAPS.airHeight + ": smaller drops, or two rides");
          return out;
        };
        const marks = new Set();
        const given = options.points.map((p, k) => {
          const at = where + " point " + k;
          fields(p, ["at", "lift", "frame", "mark", "straight", "fly"], at, "a point");
          const out = {at: spot(p.at, "point " + k), lift: p.lift === undefined ? 0 : wholeWithin(p.lift, 0, 64, at, "lift")};
          if (p.frame !== undefined) out.frame = heldFrame(p.frame, posed, at, "a point");
          if (p.mark !== undefined) {
            out.mark = name(p.mark, at, "a mark");
            if (marks.has(out.mark)) fail(at, "the mark " + show(out.mark) + " is already a point's");
            marks.add(out.mark);
          }
          out.straight = p.straight === undefined ? false : flag(p.straight, at, "straight");
          if (p.fly !== undefined) out.fly = flight(p.fly, at + " fly", out);
          return out;
        });
        // A flight's landing is a point of its own, the next one when it lies there.
        const pts = [];
        given.forEach((p, k) => {
          pts.push(p);
          if (p.fly === undefined) return;
          const next = given[k + 1];
          if (next !== undefined && next.at[0] === p.fly.to[0] && next.at[1] === p.fly.to[1]) {
            if (next.lift !== 0) fail(where + " point " + (k + 1), "a flight lands on the ground: the point it lands on has no lift");
          } else {
            pts.push({at: p.fly.to.slice(), lift: 0, straight: false});
          }
        });
        // The curve's points, lifted.
        const P = pts.map((p) => [p.at[0], p.at[1] + p.lift]);
        // A ride begins at its first key's place, as the reader asks: the first point lies on a place, within a
        // pixel, on the snow.
        if (pts[0].lift !== 0) fail(where, "the first point has a lift of " + pts[0].lift + ": a ride begins on the ground at its first key's place");
        if (!places.some((p) => Math.max(Math.abs(p.at[0] - pts[0].at[0]), Math.abs(p.at[1] - pts[0].at[1])) <= 1)) {
          fail(where, "the first point [" + pts[0].at[0] + ", " + pts[0].at[1] + "] is not on one of the places: a ride begins at its first key's place, so lay a place on it");
        }
        for (let k = 1; k < P.length; k++) {
          if (P[k][0] === P[k - 1][0] && P[k][1] === P[k - 1][1]) {
            fail(where, "points " + (k - 1) + " and " + k + " are both at [" + P[k][0] + ", " + P[k][1] + "] with their lift; the ride goes somewhere between two points");
          }
        }

        // 1. The curve: a cubic a stretch in u, 0...1, [x, y] each [c0, c1, c2, c3]; a straight stretch a line.
        const last = P.length - 1;
        const segs = [];
        for (let k = 0; k < last; k++) {
          const p1 = P[k], p2 = P[k + 1];
          if (pts[k].straight || pts[k].fly !== undefined) {
            segs.push([0, 1].map((i) => [p1[i], p2[i] - p1[i], 0, 0]));
            continue;
          }
          const p0 = k > 0 && pts[k - 1].fly === undefined ? P[k - 1] : [2 * p1[0] - p2[0], 2 * p1[1] - p2[1]];
          const p3 = k + 1 < last && pts[k + 1].fly === undefined ? P[k + 2] : [2 * p2[0] - p1[0], 2 * p2[1] - p1[1]];
          const knot = (a, b) => Math.pow((b[0] - a[0]) ** 2 + (b[1] - a[1]) ** 2, 0.25);
          const dt0 = knot(p0, p1), dt1 = knot(p1, p2), dt2 = knot(p2, p3);
          segs.push([0, 1].map((i) => {
            const t1 = ((p1[i] - p0[i]) / dt0 - (p2[i] - p0[i]) / (dt0 + dt1) + (p2[i] - p1[i]) / dt1) * dt1;
            const t2 = ((p2[i] - p1[i]) / dt1 - (p3[i] - p1[i]) / (dt1 + dt2) + (p3[i] - p2[i]) / dt2) * dt1;
            return [p1[i], t1, -3 * p1[i] + 3 * p2[i] - 2 * t1 - t2, 2 * p1[i] - 2 * p2[i] + t1 + t2];
          }));
        }
        // Where the curve is at u, 0...the stretches; a stretch's ends are its points exactly.
        const stretchOf = (u) => Math.min(Math.floor(u), last - 1);
        const at = (u) => {
          const k = stretchOf(u), s = u - k;
          if (s === 0) return P[k].slice();
          if (s === 1) return P[k + 1].slice();
          return segs[k].map((c) => c[0] + s * (c[1] + s * (c[2] + s * c[3])));
        };
        const turnOf = (u) => {
          const k = stretchOf(u), s = u - k;
          const d = segs[k].map((c) => c[1] + s * (2 * c[2] + s * 3 * c[3]));
          const dd = segs[k].map((c) => 2 * c[2] + 6 * c[3] * s);
          return {d, dd};
        };
        // Samples a stretch about every eighth of a point, with the arc length up to each: the march below finds each
        // tick's step between two of them, and the lift goes along the arc.
        const U = [0], S = [0];
        const X = [P[0][0]], Y = [P[0][1]];
        for (let k = 0; k < last; k++) {
          const n = Math.max(8, Math.ceil(Math.hypot(P[k + 1][0] - P[k][0], P[k + 1][1] - P[k][1]) * 8));
          for (let j = 1; j <= n; j++) {
            const u = j === n ? k + 1 : k + j / n, p = at(u);
            S.push(S[S.length - 1] + Math.hypot(p[0] - X[X.length - 1], p[1] - Y[Y.length - 1]));
            U.push(u); X.push(p[0]); Y.push(p[1]);
          }
        }
        const arcAt = (u) => {
          let lo = 0, hi = U.length - 1;
          while (hi - lo > 1) { const m = (lo + hi) >> 1; if (U[m] <= u) lo = m; else hi = m; }
          const f = U[hi] > U[lo] ? Math.min(1, Math.max(0, (u - U[lo]) / (U[hi] - U[lo]))) : 0;
          return S[lo] + (S[hi] - S[lo]) * f;
        };

        // 2. The ticks: from where he is, the first u at which the curve leaves the square of one point round him; the
        // axis it leaves by moves one point, the other is the curve's, rounded.
        const cheb = (p, s) => Math.max(Math.abs(p[0] - s[0]), Math.abs(p[1] - s[1]));
        const spots = [P[0].slice()], us = [0];
        // A flight's tick: {k, m}, its point and the tick of it, 1...ticks; and his height there, a whole pixel, on
        // the ticks that may be keys.
        const airOf = [undefined], airLift = [0];
        let j = 0;
        // Along the curve up to point `upTo`, where a piece ends: the ride's last point, or a flight's.
        const march = (upTo) => {
          let stop = j;
          while (stop < U.length && U[stop] <= upTo) stop++;
          while (spots.length <= CAPS.trackLoop * 24) {
            const s = spots[spots.length - 1], u0 = us[us.length - 1];
            while (j < stop && (U[j] <= u0 || cheb([X[j], Y[j]], s) < 1)) j++;
            if (j === stop) break;
            let lo = Math.max(u0, U[j - 1]), hi = U[j];
            for (let b = 0; b < 48; b++) {
              const m = (lo + hi) / 2;
              if (cheb(at(m), s) < 1) lo = m; else hi = m;
            }
            const c = at(hi), dx = c[0] - s[0], dy = c[1] - s[1];
            const clamp = (v) => Math.max(-1, Math.min(1, Math.round(v)));
            spots.push(Math.abs(dx) >= Math.abs(dy) ? [s[0] + Math.sign(dx), s[1] + clamp(dy)] : [s[0] + clamp(dx), s[1] + Math.sign(dy)]);
            us.push(hi);
            airOf.push(undefined);
            airLift.push(0);
          }
          const end = spots[spots.length - 1];
          if (end[0] !== P[upTo][0] || end[1] !== P[upTo][1]) {
            fail(where, "the ride ends at [" + end[0] + ", " + end[1] + "], not its last point; it is longer than a track's " + CAPS.trackLoop + " s");
          }
        };
        // A flight from point k: his ground spot goes straight from under him, `drop` lower, to its landing, at a
        // pixel a tick or slower, and he is drawn on the parabola from where he leaves to `top` over it and down to the
        // landing; his height is the one less the other.
        const fly = (k) => {
          const f = pts[k].fly, n = f.ticks, at0 = where + " point " + given.indexOf(pts[k]) + " fly";
          const s0 = P[k], to = P[k + 1], A = [s0[0], s0[1] - f.drop];
          const far = cheb(to, A);
          if (far > n) fail(at0, "the ground under him goes " + far + " scene pixels in " + n + " ticks: at most one a tick, so more ticks or a nearer landing");
          const D = to[1] - s0[1];
          if (D > f.top) fail(at0, "he lands " + D + " over where he leaves, higher than the top, " + f.top);
          const b = f.top > 0 ? (2 * f.top / n) * (1 + Math.sqrt(1 - D / f.top)) : 0;
          const c = f.top > 0 ? b * b / (4 * f.top) : -D / (n * n);
          const drawn = (m) => m === n ? to[1] : s0[1] + b * m - c * m * m;
          const ground = (m) => [0, 1].map((i) => A[i] + (to[i] - A[i]) * m / n);
          let before = 0;
          for (let m = 1; m <= n; m++) {
            const height = drawn(m) - ground(m)[1];
            if (m < n && !(height > 0)) fail(at0, "he would be under the ground on tick " + m + " of the flight: a higher top, a larger drop or fewer ticks");
            if (height > CAPS.airHeight) fail(at0, "he would be " + Math.round(height) + " over the ground on tick " + m + ", more than " + CAPS.airHeight);
            const fall = Math.abs(drawn(m) - drawn(m - 1));
            if (fall > CAPS.airStep) fail(at0, "he would move " + Math.round(fall * 10) / 10 + " scene pixels on tick " + m + " of the flight, more than a fall's " + CAPS.airStep + ": more ticks or a lower top");
            if (m > 1 && Math.abs(height - before) > CAPS.airStep) fail(at0, "his height over the ground would change by more than " + CAPS.airStep + " on tick " + m + ": more ticks, a lower top or a gentler landing");
            before = height;
          }
          for (let m = 1; m <= n; m++) {
            const g = m === n ? to.slice() : ground(m).map((v) => Math.round(v));
            spots.push(g);
            us.push(k + m / n);
            airOf.push(m < n ? {k, m} : undefined);
            airLift.push(m < n ? Math.max(1, Math.round(drawn(m)) - g[1]) : 0);
          }
        };
        for (let k = 0; k < last; k++) {
          if (pts[k].fly === undefined) continue;
          march(k);
          fly(k);
        }
        march(last);
        const ticks = spots.length - 1;
        if ((t0 + ticks) / 24 >= CAPS.trackLoop) fail(where, "the ride takes " + (t0 + ticks) / 24 + " s, a track's loop is at most " + CAPS.trackLoop);
        // The tick at each point: the last whose u has not passed it.
        const tickOf = P.map((_, k) => {
          let i = 0;
          while (i < ticks && us[i + 1] <= k + 1e-6) i++;
          return i;
        });
        tickOf[last] = ticks;

        // The lift a tick, along the arc of its stretch.
        const lifts = us.map((u) => {
          const k = stretchOf(u), a = arcAt(k), b = arcAt(k + 1);
          const f = b > a ? (arcAt(u) - a) / (b - a) : 0;
          return Math.round(pts[k].lift + (pts[k + 1].lift - pts[k].lift) * f);
        });

        // 3. Heading and lean a tick from the curve, never from the steps. The lean is v²κ, v his speed along the
        // curve at one point a tick on the larger axis.
        const headingOf = [], raw = [];
        for (let i = 0; i <= ticks; i++) {
          const {d, dd} = turnOf(us[i]);
          const size = Math.hypot(d[0], d[1]);
          headingOf.push(Math.atan2(d[0], -d[1]) * 180 / Math.PI);
          const v = size / Math.max(Math.abs(d[0]), Math.abs(d[1]));
          raw.push(size > 0 ? v * v * (d[0] * dd[1] - d[1] * dd[0]) / (size * size * size) : 0);
        }
        // The point whose frame holds a tick, if any.
        const held = new Array(ticks + 1).fill(undefined);
        pts.forEach((p, k) => {
          if (p.frame === undefined) return;
          const until = k < last ? tickOf[k + 1] : ticks + 1;
          for (let i = tickOf[k]; i < until; i++) held[i] = p.frame;
        });
        // In a flight his drawing is held: the point's frame, else the one he leaves in (HOLD), each of the flight's
        // frames from its tick on; on a landing that ends the ride too.
        const HOLD = -1;
        pts.forEach((p, k) => {
          if (p.fly === undefined) return;
          const from = tickOf[k], n = p.fly.ticks;
          let named = held[from];
          for (let m = 0; m < n || (m === n && from + n === ticks); m++) {
            for (const [tick, frame] of p.fly.frames) if (tick === m) named = frame;
            if (named !== undefined) held[from + m] = named;
            else if (m > 0) held[from + m] = HOLD;
          }
        });
        // Looked `ahead` ticks on, then damped forward and back, so the damping adds no lag of its own.
        // He sets off from rest and gathers speed over his first CARVE_START ticks, so a turn there asks less of a lean
        // (v² of a speed that grows as the ticks do), and the ride's tightest turn is one he takes at speed.
        for (let i = 0; i < CARVE_START && i <= ticks; i++) raw[i] *= ((i + 1) / CARVE_START) ** 2;
        const damped = raw.map((_, i) => raw[Math.min(ticks, i + ahead)]);
        for (let i = 1; i <= ticks; i++) damped[i] = damped[i - 1] + (damped[i] - damped[i - 1]) * CARVE_DAMP;
        for (let i = ticks - 1; i >= 0; i--) damped[i] = damped[i + 1] + (damped[i] - damped[i + 1]) * CARVE_DAMP;
        let peak = 0;
        for (let i = 0; i <= ticks; i++) if (held[i] === undefined) peak = Math.max(peak, Math.abs(damped[i]));
        // The lean wanted a tick, in steps: the ride's tightest is 2.
        const wanted = damped.map((d) => peak === 0 ? 0 : 2 * d / peak);
        const leanOf = (i) => {
          const a = Math.abs(wanted[i]);
          const q = a < CARVE_LEAN_ONE ? 0 : a < CARVE_LEAN_TWO ? 1 : 2;
          return wanted[i] < 0 ? -q : q;
        };

        // 4. The nearest entry, a heading step (the table's finest) weighing as one lean; facing left mirrored. An
        // entry may show on a tick only if it does not lean against the lean wanted there, and leans two steps only
        // where that is wanted at 1.1 or more.
        const headings = [...new Set(table.map((e) => e.heading))].sort((a, b) => a - b);
        let unit = Infinity;
        for (let k = 1; k < headings.length; k++) unit = Math.min(unit, headings[k] - headings[k - 1]);
        if (!Number.isFinite(unit)) unit = 1;
        const sign = facing ? 1 : -1;
        // Whether an entry leans to the side wanted on a tick (or upright), and whether it may lean as far as it does.
        const sided = (e, i) => e.lean * sign * wanted[i] >= 0;
        const deep = (e, i) => Math.abs(e.lean) < 2 || Math.abs(wanted[i]) >= CARVE_LEAN_TWO;
        const nearest = (i, allowed, lean) => {
          const heading = sign * headingOf[i];
          // Where none is allowed, the nearest on the lean's side within a step of the lean shown; else the nearest.
          let best = null, bestScore = Infinity, near = null, nearScore = Infinity, any = null, anyScore = Infinity;
          for (const e of table) {
            let dh = (e.heading - heading) % 360;
            if (dh > 180) dh -= 360;
            if (dh < -180) dh += 360;
            const score = (dh / unit) ** 2 + (e.lean - lean) ** 2;
            if (score < anyScore - 1e-9) { any = e; anyScore = score; }
            if (sided(e, i) && stepped(e, i) && score < nearScore - 1e-9) { near = e; nearScore = score; }
            if (allowed(e) && score < bestScore - 1e-9) { best = e; bestScore = score; }
          }
          return (best || near || any).frame;
        };
        const entryOf = new Map(table.map((e) => [e.frame, e]));
        // The first tick from each on which a point's frame holds.
        const nextHeld = new Array(ticks + 2).fill(Infinity);
        for (let i = ticks; i >= 0; i--) nextHeld[i] = held[i] !== undefined ? i : nextHeld[i + 1];
        // An entry may begin on tick i if it leans two steps only where that is wanted there, and to the side wanted
        // for as long as it is held, up to a point's frame; and the lean, quantized, that holds over all of that,
        // which the nearest entry is sought for.
        const holding = (i) => Math.min(ticks + 1, i + hold, nextHeld[i]);
        // The lean shown on the tick before i, a point's frame upright; and whether an entry is within a step of it.
        const shownLean = (i) => {
          const e = i > 0 ? entryOf.get(frames[i - 1]) : undefined;
          return e === undefined ? 0 : e.lean;
        };
        const stepped = (e, i) => Math.abs(e.lean - shownLean(i)) <= 1;
        // The ticks from i on that a lean of `side` (the lean wanted's sign) is wanted at a step or more, up to `again`, a
        // point's frame or the ride's end.
        const keeps = (i, side) => {
          let j = i;
          while (j - i < again && j < nextHeld[i] && j <= ticks && leanOf(j) * side > 0) j++;
          return j - i;
        };
        const begins = (e, i) => {
          if (!stepped(e, i) || !deep(e, i)) return false;
          // After two steps, another drawing of two only where a step at least is wanted for all its hold: else the
          // lean would stay deep past the turn's middle and have to fall two steps at once on its far side.
          const again2 = Math.abs(e.lean) === 2 && Math.abs(shownLean(i)) === 2;
          for (let j = i; j < holding(i); j++) if (!sided(e, j) || (again2 && Math.abs(wanted[j]) < CARVE_LEAN_ONE)) return false;
          // A lean begun from upright is wanted for `again` ticks, or it is not begun: else he nods to one side and is
          // upright again a moment later (judge 3's tick 456).
          if (shownLean(i) === 0 && e.lean !== 0) {
            const side = Math.sign(e.lean * sign);
            if (keeps(i, side) < Math.min(again, nextHeld[i] - i, ticks + 1 - i)) return false;
          }
          return true;
        };
        // A lean of a step held through a gap of upright no longer than `again` that the same lean follows, where the
        // lean wanted keeps its side all through: else he straightens for a moment inside one turn (judge 3's 544).
        const bridged = (i) => {
          const shown = shownLean(i) * sign;
          if (Math.abs(shown) !== 1 || leanOf(i) !== 0) return false;
          for (let j = i; j <= Math.min(ticks, i + again) && j < nextHeld[i]; j++) {
            if (wanted[j] * shown < 0) return false;
            if (leanOf(j) * shown > 0) return true;
          }
          return false;
        };
        const leanFrom = (i) => {
          const q = bridged(i) ? shownLean(i) * sign : leanOf(i);
          for (let j = i + 1; j < holding(i); j++) if (leanOf(j) * q < 0) return 0;
          return sign * q;
        };
        const frames = [];
        const leftAt = new Map();
        let run = 0;
        for (let i = 0; i <= ticks; i++) {
          if (held[i] !== undefined) {
            if (i > 0 && held[i - 1] === undefined) leftAt.set(frames[i - 1], i);
            frames.push(held[i] === HOLD ? frames[i - 1] : held[i]);
            run = 0;
            continue;
          }
          if (i === 0 || held[i - 1] !== undefined) { frames.push(nearest(i, (e) => begins(e, i), leanFrom(i))); run = 1; continue; }
          const now = frames[i - 1], shown = entryOf.get(now);
          const left = (frame) => leftAt.has(frame) && i - leftAt.get(frame) < again;
          // Another entry, if one may begin: one he has not just left if there is one.
          const other = () => {
            const fresh = nearest(i, (e) => e.frame !== now && begins(e, i) && !left(e.frame), leanFrom(i));
            return fresh !== now && begins(entryOf.get(fresh), i) ? fresh : nearest(i, (e) => e.frame !== now && begins(e, i), leanFrom(i));
          };
          let next = now;
          if (shown !== undefined && !sided(shown, i)) {
            // The lean's side outranks the hold and the rule against coming back.
            next = other();
          } else if (run >= hold) {
            if (shown !== undefined && !deep(shown, i) && nextHeld[i] - i >= hold) {
              // Two steps of lean end where they are no longer wanted, unless a point's frame would cut the next short.
              next = other();
            } else {
              const want = nearest(i, (e) => begins(e, i), leanFrom(i));
              // Not a drawing that a point's frame would cut short, nor one he left a moment ago: the one shown holds.
              if (want !== now && nextHeld[i] - i >= hold && !left(want)) next = want;
            }
          }
          if (next !== now) { leftAt.set(now, i); run = 1; } else run++;
          frames.push(next);
        }
        // A last drawing shorter than its hold keeps the one before.
        let tail = ticks;
        while (tail > 0 && held[tail - 1] === undefined && frames[tail - 1] === frames[ticks]) tail--;
        if (held[ticks] === undefined && tail > 0 && held[tail - 1] === undefined && ticks - tail + 1 < hold) {
          for (let i = tail; i <= ticks; i++) frames[i] = frames[tail - 1];
        }

        // 5. The keys: the first and last ticks, each where the drawing changes or a point is marked, and the end of
        // every longest span the track can carry: its ticks as many as its larger axis's points, so that he moves
        // exactly one a tick there too, and its line within half a point of the curve on its smaller axis at every
        // tick. The track's line, rounded as Track.spot rounds it, is then his feet. A span with a tick at an exact
        // half point is not taken, since the window's own pixels would decide which way that rounds.
        //
        // Where the curve is on the other axis at the tick's point on each axis, searched within two ticks of its own u
        // (NaN where it does not cross there, which no span carries).
        const across = spots.map((s, m) => [0, 1].map((A) => {
          const from = us[Math.max(0, m - 2)], to = us[Math.min(ticks, m + 2)];
          let lo = 0, hi = U.length - 1;
          while (hi - lo > 1) { const c = (lo + hi) >> 1; if (U[c] <= from) lo = c; else hi = c; }
          const Z = A === 0 ? [X, Y] : [Y, X];
          let best = NaN, near = Infinity;
          for (let q = lo; q + 1 < U.length && U[q] <= to; q++) {
            const a = Z[0][q] - s[A], b = Z[0][q + 1] - s[A];
            if (a * b > 0 || a === b) continue;
            const f = a === 0 ? 0 : a / (a - b), u = U[q] + (U[q + 1] - U[q]) * f;
            if (Math.abs(u - us[m]) < near) { near = Math.abs(u - us[m]); best = Z[1][q] + (Z[1][q + 1] - Z[1][q]) * f; }
          }
          return best;
        }));
        // Whether the span from tick a to tick b carries the ride: 1 if it does, 0 if not, -1 if its line is so far
        // from the curve somewhere that no longer span from a will carry it either.
        const carries = (a, b) => {
          const d = [spots[b][0] - spots[a][0], spots[b][1] - spots[a][1]], n = b - a;
          if (Math.max(Math.abs(d[0]), Math.abs(d[1])) !== n) return 0;
          const A = Math.abs(d[0]) === n ? 0 : 1, B = 1 - A;
          let fits = 1;
          for (let m = a + 1; m < b; m++) {
            const num = d[B] * (m - a), off = Math.abs(spots[a][B] + num / n - across[m][A]);
            if (off > CARVE_HOPELESS) return -1;
            if (!(off <= 0.5) || ((2 * Math.abs(num)) % n === 0 && ((2 * Math.abs(num)) / n) % 2 === 1)) fits = 0;
          }
          return fits;
        };
        // A marked point's tick is a key too, so his feet are on the point there; and a flight's take-off, its first
        // tick in the air and its landing.
        const marked = new Set(pts.flatMap((p, k) => p.mark === undefined ? [] : [tickOf[k]]));
        pts.forEach((p, k) => {
          if (p.fly !== undefined) for (const i of [tickOf[k], tickOf[k] + 1, tickOf[k] + p.fly.ticks]) marked.add(i);
        });
        // Whether a line from a value at tick a to one at tick b, whole numbers, passes a half on a tick between: the
        // window's own rounding would decide it.
        const halves = (va, vb, a, b) => {
          for (let m = a + 1; m < b; m++) {
            const num = Math.abs((vb - va) * (m - a));
            if ((2 * num) % (b - a) === 0 && ((2 * num) / (b - a)) % 2 === 1) return true;
          }
          return false;
        };
        // In the air: the longest span of at most CARVE_AIR_KEYS ticks up to the next tick that must be a key on which
        // neither the ground nor his drawn row passes a half.
        const airSpan = (a) => {
          let stop = a + 1;
          while (stop < a + CARVE_AIR_KEYS && airOf[stop] !== undefined && frames[stop] === frames[a] && !marked.has(stop)) stop++;
          for (let b = stop; b > a + 1; b--) {
            const drawnA = spots[a][1] + airLift[a], drawnB = spots[b][1] + airLift[b];
            if (!halves(spots[a][0], spots[b][0], a, b) && !halves(spots[a][1], spots[b][1], a, b) && !halves(drawnA, drawnB, a, b)) return b;
          }
          return a + 1;
        };
        const keyTicks = [0];
        while (keyTicks[keyTicks.length - 1] < ticks) {
          const a = keyTicks[keyTicks.length - 1];
          if (airOf[a] !== undefined) {
            keyTicks.push(airSpan(a));
            continue;
          }
          let next = a + 1;
          while (next < ticks && frames[next] === frames[a] && !marked.has(next)) next++;
          let b = a + 1;
          for (let c = a + 2; c <= next; c++) {
            const r = carries(a, c);
            if (r === 1) b = c;
            else if (r < 0) break;
          }
          keyTicks.push(b);
        }
        const count = keyTicks.length + (t0 > 0 ? 1 : 0);
        if (count > CAPS.trackKeys) {
          fail(where, "the ride needs " + count + " keys, more than a track's " + CAPS.trackKeys + ": fewer turns, a longer hold, or two rides");
        }
        const keyAt = (i, tick) => {
          const s = spots[i];
          let best = null, far = Infinity;
          for (const p of places) {
            const dx = s[0] - p.at[0], dy = s[1] - p.at[1];
            if (Math.abs(dx) > 64 || Math.abs(dy) > 64) continue;
            if (Math.hypot(dx, dy) < far) { best = p; far = Math.hypot(dx, dy); }
          }
          if (best === null) fail(where, "no place within 64 of the ride's tick " + i + " at [" + s[0] + ", " + s[1] + "] for its key");
          const key = {t: tick / 24, place: best.name, pose: posed, frame: frames[i]};
          const dx = s[0] - best.at[0], dy = s[1] - best.at[1];
          if (dx || dy) key.by = {dx, dy};
          if (airLift[i] !== 0) key.lift = airLift[i];
          return key;
        };
        const keys = (t0 > 0 ? [keyAt(0, 0)] : []).concat(keyTicks.map((i) => keyAt(i, t0 + i)));
        t.track(trackName, CAPS.trackLoop, keys, {rigid: true});
        // His feet a tick: the track's line rounded, under the lift; in the air the ground under him and his height,
        // his drawn row rounded once as the app rounds it (Track.placed).
        const feet = [];
        for (let k = 1; k < keyTicks.length; k++) {
          const a = keyTicks[k - 1], b = keyTicks[k];
          for (let m = k === 1 ? a : a + 1; m <= b; m++) {
            const s = [0, 1].map((i) => spots[a][i] + Math.round((spots[b][i] - spots[a][i]) * (m - a) / (b - a)));
            if (airLift[a] === 0 && airLift[b] === 0) {
              feet.push([s[0], s[1] - lifts[m], lifts[m]]);
              continue;
            }
            const drawnA = spots[a][1] + airLift[a], drawnB = spots[b][1] + airLift[b];
            const drawn = drawnA + Math.round((drawnB - drawnA) * (m - a) / (b - a));
            feet.push([s[0], s[1], drawn - s[1]]);
          }
        }
        const out = {};
        pts.forEach((p, k) => { if (p.mark !== undefined) out[p.mark] = tickOf[k]; });
        return {seconds: (t0 + ticks) / 24, feet, frames: frames.slice(0, ticks + 1), marks: out};
      },

      // A track of keys {t, place, pose, frame, facingRight, walk, by, jump, script, lift}, t rising inside 0..<loop
      // seconds. `frame` holds a frame of the key's pose (on a ride, of the pose a key before it named, or the step's)
      // instead of the clock's. On a ride only, `by: {dx, dy}` moves him whole scene pixels from the place, dx right and
      // dy up, each −64...64, and `jump: true` cuts: he stays where the key before had him until this key's time, then
      // is put here, with the new drawing the key names (a pose or a frame). On a rigid ride only, `lift` is his height
      // in the air over the ground the key puts him on, 0...96 scene pixels, written when it is not 0: the ground under
      // him moves a pixel a tick as ever, his height and his drawn row as a fall does, at most 6 a tick, and the ground
      // changes its level only on the tick he leaves an edge or lands (t.carve's `fly` writes such keys). On the
      // routine's track only, `script` names a script without schedules that the key starts when he is there.
      // `options` may say {rigid: true}, a ride's alone: only the first key's place is held in the window and every
      // other key keeps its distance from it as the places lie, so the ride keeps its shape at every window size and
      // may take him out of the window, under its bottom edge. A rigid track takes no cut.
      track(trackName, loop, keys, options) {
        const chain = chainHere();
        const where = "t.track(" + show(trackName) + ")";
        fresh(doc.tracks, trackName, "tracks", CAPS.tracks, where, "a track");
        let rigid = false;
        if (options !== undefined) {
          fields(options, ["rigid"], where, "a track's options");
          if (options.rigid !== undefined) rigid = flag(options.rigid, where, "rigid");
        }
        number(loop, where, "a loop");
        if (!(loop > 0 && loop <= CAPS.trackLoop)) fail(where, "a loop is more than 0 and at most " + CAPS.trackLoop + " s, not " + loop);
        list(keys, 1, CAPS.trackKeys, where, "a track's keys");
        const out = keys.map((key, k) => {
          const at = where + " key " + k;
          fields(key, ["t", "place", "pose", "frame", "facingRight", "walk", "by", "jump", "script", "lift"], at, "a key");
          const time = number(key.t, at, "t");
          if (!(time >= 0 && time < loop)) fail(at, "t " + time + " is outside its loop, 0..<" + loop);
          if (k > 0 && time <= keys[k - 1].t) fail(at, time + " after " + keys[k - 1].t + ": keys go up in t");
          const result = {t: time, place: name(key.place, at, "place")};
          if (key.pose !== undefined) result.pose = pose(key.pose, at);
          if (key.frame !== undefined) result.frame = heldFrame(key.frame, result.pose, at, "a key");
          if (key.facingRight !== undefined) result.facingRight = flag(key.facingRight, at, "facingRight");
          if (key.walk !== undefined) result.walk = flag(key.walk, at, "walk");
          if (key.by !== undefined) {
            fields(key.by, ["dx", "dy"], at, "an offset");
            result.by = {dx: wholeWithin(key.by.dx, -64, 64, at, "an offset's dx"), dy: wholeWithin(key.by.dy, -64, 64, at, "an offset's dy")};
          }
          if (key.lift !== undefined) {
            const lift = number(key.lift, at, "a height");
            if (!(lift >= 0 && lift <= CAPS.airHeight)) fail(at, "a height in the air is 0..." + CAPS.airHeight + " scene pixels, not " + lift);
            if (lift !== 0 && !rigid) fail(at, "a height lifts him on a rigid ride, and this track is not rigid");
            if (lift !== 0) result.lift = lift;
          }
          if (key.jump !== undefined && flag(key.jump, at, "jump")) {
            if (rigid) fail(at, "a rigid track keeps its shape from its first key, and a cut would break it");
            if (result.pose === undefined && result.frame === undefined) fail(at, "only a new drawing jumps: a key that cuts names a pose or a frame");
            result.jump = true;
          }
          if (key.script !== undefined) result.script = name(key.script, at, "script");
          return result;
        });
        doc.tracks[trackName] = rigid ? {loop, keys: out, rigid: true} : {loop, keys: out};
        thingRows.things["track:" + trackName] = chain;
      },

      // The theme's own events, in seeded slots: {salt, slotSeconds, chance, seconds, when, activity, quiet}, `when` the
      // engine's EventCondition {sun, clearAtMost, windBelow, windAtLeast, windAtMost, dry, months, …}. With
      // `activity: true` the schedule is the man's own activity, as his fishing is: a script of his names it and no
      // item is drawn by it, and the reader holds its share of the time apart from the events' 8 %, to 8 % of its own.
      // With `quiet: true` the schedule is small still things (fireflies), up to a quarter of the time of their own:
      // items of it only, in a sprites layer, standing still, each flipbook at most 32 x 32, and no script names it.
      schedule(kind, options) {
        const chain = chainHere();
        const where = "t.schedule(" + show(kind) + ")";
        name(kind, where, "a schedule's kind");
        if (scheduleKinds.has(kind)) fail(where, show(kind) + " is already a schedule's kind");
        if (doc.schedules.length >= CAPS.schedules) fail(where, "a doc has at most " + CAPS.schedules + " schedules");
        fields(options, ["salt", "slotSeconds", "chance", "seconds", "when", "activity", "quiet"], where, "a schedule");
        const quiet = options.quiet === undefined ? false : flag(options.quiet, where, "quiet");
        const activity = options.activity === undefined ? false : flag(options.activity, where, "activity");
        const slot = within(options.slotSeconds, CAPS.slotSeconds[0], CAPS.slotSeconds[1], where, "a slot", " s");
        const seconds = number(options.seconds, where, "seconds");
        if (!(seconds > 0 && seconds <= slot)) fail(where, "an event lasts more than 0 s and at most its slot, not " + seconds + " s");
        const schedule = {
          kind, salt: wholeWithin(options.salt, 0, CAPS.salt, where, "a salt"), slotSeconds: slot,
          chance: within(options.chance, 0, 1, where, "a chance"), seconds, when: eventCondition(options.when, where),
        };
        if (activity) schedule.activity = true;
        if (quiet) schedule.quiet = true;
        scheduleKinds.add(kind);
        doc.schedules.push(schedule);
        thingRows.things["schedule:" + kind] = chain;
      },

      // The man's routine by priority, the first entry that holds winning: {name, when, place or track,
      // pose, facingRight}.
      routine(entries) {
        const where = "t.routine";
        if (doc.routine !== null) fail(where, "the routine is given once");
        list(entries, 0, CAPS.routine, where, "the routine's entries");
        doc.routine = entries.map((entry, k) => {
          const at = where + " entry " + k;
          fields(entry, ["name", "when", "place", "pose", "facingRight", "track"], at, "an entry");
          if (entry.when === undefined) fail(at, "an entry needs a when; [\"always\"] always holds");
          const out = {name: text(entry.name, at, "name"), when: condition(entry.when, at)};
          for (const atom of out.when.all) {
            const asked = atom.startsWith("not-") ? atom.slice(4) : atom;
            if (asked.startsWith("at:") || asked.startsWith("by:")) {
              fail(at, "the routine says where he goes; it cannot ask where he stands (" + atom + ")");
            }
          }
          if ((entry.place === undefined) === (entry.track === undefined)) fail(at, "an entry names a place or a track, one of them");
          if (entry.place !== undefined) out.place = name(entry.place, at, "place");
          if (entry.pose !== undefined) out.pose = pose(entry.pose, at);
          if (entry.facingRight !== undefined) out.facingRight = flag(entry.facingRight, at, "facingRight");
          if (entry.track !== undefined) out.track = name(entry.track, at, "track");
          return out;
        });
      },

      // Where the man runs when a question waits, in which pose, and the beam layer he lights. `asking` and `done`
      // name scripts of the theme's he plays there, one while a question waits and one when Claude is done; their
      // steps carry the marks `alarm: "lit" | "held" | "back"`, and the reader holds them to the alarm's rules
      // (vocabulary.md, "The alarm"). Written only when given, so a theme without bakes to the bytes it did.
      alarm(options) {
        const where = "t.alarm";
        if (doc.alarm !== null) fail(where, "the alarm is given once");
        fields(options, ["place", "pose", "beamLayer", "asking", "done"], where, "the alarm");
        doc.alarm = {
          place: name(options.place, where, "place"), pose: pose(options.pose, where),
          beamLayer: name(options.beamLayer, where, "beamLayer"),
        };
        for (const key of ["asking", "done"]) {
          if (options[key] !== undefined) doc.alarm[key] = name(options[key], where, key);
        }
      },

      // The theme's script for the sending, given once: when a swarm starts while he stands at rest at its place in a
      // pose the gesture has no drawing over (his fishing), he plays it, frees his hands within the lead and makes
      // the gesture over its step marked `send: true`. The reader holds it to its rules, which are the alarm's
      // script's where they carry over. Written only when given, so a theme without bakes to the bytes it did.
      send(scriptName) {
        const where = "t.send";
        if (doc.send !== undefined) fail(where, "the sending's script is given once");
        doc.send = name(scriptName, where, "the sending's script");
      },

      // The places the theme gives cozydev's own doings, each optional: `tea`, where the man drinks his tea (without
      // it he sits down where he stands), `garden`, the two ends, left then right, of the ground his garden grows
      // on (without it none is drawn), and `conjure`, where he stands to conjure the garden's waiting mushrooms
      // (without it they come up by themselves). `rail` is 1...3 spots {place, facingRight} at a railing where he
      // drinks his tea standing; it needs `tea`, the place of the table, and each spot is reached from it by walking.
      // `teaFacingRight` says which way he faces that table (without it he keeps the way he arrived). `railTall`,
      // `tableTall` and `gazeTall` say how tall the tea rail, the table and the stars' rail are, `cozy.reach`'s
      // `teaRail`, `teaTable` and `starRail`: a rail and a table he uses say theirs, and so does a theme that has him
      // in `gaze`.
      spots(options) {
        const where = "t.spots";
        if (doc.spots !== undefined) fail(where, "the spots are given once");
        fields(options, ["tea", "teaFacingRight", "rail", "garden", "conjure", "railTall", "tableTall", "gazeTall"], where, where);
        const out = {};
        if (options.tea !== undefined) out.tea = name(options.tea, where, "tea");
        if (options.teaFacingRight !== undefined) out.teaFacingRight = flag(options.teaFacingRight, where, "teaFacingRight");
        if (options.rail !== undefined) {
          list(options.rail, 1, 3, where, "the rail");
          if (options.tea === undefined) fail(where, "a rail needs the tea place");
          const seen = dict();
          out.rail = options.rail.map((spot, k) => {
            const what = "rail spot " + k;
            fields(spot, ["place", "facingRight"], where, what);
            const place = name(spot.place, where, what + " place");
            if (seen[place]) fail(where, "the rail's spots are distinct places, and " + show(place) + " is twice");
            seen[place] = true;
            return {place, facingRight: flag(spot.facingRight, where, what + " facingRight")};
          });
        }
        if (options.garden !== undefined) {
          const ends = options.garden;
          if (!Array.isArray(ends)) throw new TypeError(where + ": the garden is a list, not " + show(ends));
          if (ends.length !== 2) fail(where, "the garden is its two ends, left then right, not " + ends.length + " of them");
          ends.forEach((end, k) => name(end, where, "garden end " + k));
          if (ends[0] === ends[1]) fail(where, "the garden runs between two places, not " + show(ends[0]) + " twice");
          out.garden = [ends[0], ends[1]];
        }
        if (options.conjure !== undefined) out.conjure = name(options.conjure, where, "conjure");
        // The heights of the tea rail, the table and the stars' rail, in scene pixels: his frames are drawn for
        // `cozy.reach`'s, and the reader refuses others.
        for (const key of ["railTall", "tableTall", "gazeTall"]) {
          if (options[key] !== undefined) out[key] = whole(options[key], where, key);
        }
        doc.spots = out;
      },

      // A script of steps {seconds, place, pose, frame, facingRight, show, hide, hidden, lift, ride, carry}. "catch" and
      // "grill" run from the signals; a script with options {starts: "tenth"} is started by a new tenth of the
      // context in the catch's stead, names no schedule and no key names it, and only one script starts on a tenth,
      // a catch counted; any other names 1...4 schedules whose events start it, options {schedules}, or
      // names none and is started by a key of the routine's track (t.doc() checks that one does). `frame` holds a frame
      // of the step's pose instead of the clock's. A step that
      // names a place begins once the man stands there: until then its seconds do not run and it shows and hides
      // nothing. A hidden step has him out of sight where he stands for its seconds, and names no place. A lift
      // {from, to} raises his feet over where he stands, whole points 0...64, from `from` to `to` eased over its
      // seconds, in sight; it names no place and does not hide him. A ride names a track of at least two keys, or a
      // list of 2...8 such tracks of one length (a name may repeat), of which the slot of the event that started the
      // script picks one, the same number for each of the script's ride steps: he walks to its first key's place,
      // where the step waits for him, then his feet follow the track for the step's seconds in his pose, and the step
      // leaves him at the key it has reached; a ride names no place, is not hidden and lifts nobody. `carry: "skis"`
      // has him walk to the step's place with his skis under his arm and stand there
      // with them, unless the step names a pose of its own; `carry: "skisOnBack"` the same with his skis and poles on
      // his back, and up a way in "ladder" in "ladderCarry"; nothing is kept once the step ends, and a ride or a hidden
      // step carries nothing. A script with options {waits: true} never cuts in on a script that has him: a
      // schedule's starts once he is free, where its event's clock stands then, or not at all once past its end.
      // "catch" and "grill" do not wait.
      // A thing a script step may have him carry, `carry: [<id>, ...]`: a plate of the theme's that no layer's item
      // draws, held in his arms ({held: "arms"}, at most 12 × 12 pt) or led beside him ({held: "led"}, at most 16 × 14
      // pt), and gripped at `grip`, {x, y}, a pixel of the plate his hand takes it by. A step that lists several
      // carries the first whose `when` holds as it begins. `setDown` names the place he stands at to set it down, where
      // it lands as it stands on the theme's ground: a step of the script after one that carries it, named
      // `place: "carried"`, walks there. `down` names the plate drawn while it stands set down, in place of its own,
      // no larger than a thing held that way may be. Each is written only when a theme has one, so a theme without
      // bakes to the bytes it did.
      carried(id, options) {
        const where = "t.carried(" + show(id) + ")";
        if (doc.carried === undefined) doc.carried = dict();
        fresh(doc.carried, id, "carried things", CAPS.carried, where, "a carried thing");
        fields(options, ["plate", "held", "grip", "when", "setDown", "down"], where, "a carried thing");
        if (options.held === undefined) fail(where, "a carried thing is held in his arms or led: held is \"arms\" or \"led\"");
        if (options.grip === undefined) fail(where, "a carried thing has a grip, {x, y}, the pixel of its plate his hand takes");
        fields(options.grip, ["x", "y"], where, "a grip");
        const thing = {
          plate: name(options.plate, where, "plate"),
          held: oneOf(options.held, ["arms", "led"], where, "how he holds a thing he carries"),
          grip: [wholeWithin(options.grip.x, 0, CAPS.plateSide, where, "a grip's x"), wholeWithin(options.grip.y, 0, CAPS.plateSide, where, "a grip's y")],
        };
        if (options.when !== undefined) thing.when = condition(options.when, where);
        if (options.setDown !== undefined) thing.setDown = name(options.setDown, where, "setDown");
        if (options.down !== undefined) thing.down = name(options.down, where, "down");
        doc.carried[id] = thing;
      },

      script(scriptName, steps, options) {
        const chain = chainHere();
        const where = "t.script(" + show(scriptName) + ")";
        fresh(doc.scripts, scriptName, "scripts", CAPS.scripts, where, "a script");
        list(steps, 1, CAPS.scriptSteps, where, "a script's steps");
        const out = steps.map((step, k) => {
          const at = where + " step " + k;
          fields(step, ["seconds", "place", "pose", "frame", "facingRight", "show", "hide", "hidden", "lift", "ride", "carry", "alarm", "send"], at, "a step");
          const seconds = number(step.seconds, at, "seconds");
          if (!(seconds > 0 && seconds <= CAPS.stepSeconds)) fail(at, "a step lasts more than 0 and at most " + CAPS.stepSeconds + " s, not " + seconds);
          const result = {seconds};
          if (step.place !== undefined) result.place = name(step.place, at, "place");
          if (step.pose !== undefined) result.pose = pose(step.pose, at);
          if (step.frame !== undefined) {
            if (result.pose === undefined) fail(at, "a step holds a frame of its pose, and this one names no pose");
            result.frame = heldFrame(step.frame, result.pose, at, "a step");
          }
          // Which way he faces there once at rest; left out, the way he faced on arriving.
          if (step.facingRight !== undefined) result.facingRight = flag(step.facingRight, at, "facingRight");
          for (const key of ["show", "hide"]) {
            if (step[key] === undefined) continue;
            if (!Array.isArray(step[key])) throw new TypeError(at + ": " + key + " is a list of item ids, not " + show(step[key]));
            if (step[key].length > CAPS.shown) fail(at, "a step can " + key + " at most " + CAPS.shown + " items, not " + step[key].length);
            result[key] = step[key].map((id) => name(id, at, key + "'s ids"));
          }
          if (step.hidden !== undefined && flag(step.hidden, at, "hidden")) {
            if (result.place !== undefined) fail(at, "a hidden step hides him where he stands and names no place to walk to unseen");
            if (seconds > CAPS.hiddenSeconds) fail(at, "a hidden step lasts at most " + CAPS.hiddenSeconds + " s, not " + seconds);
            result.hidden = true;
          }
          if (step.lift !== undefined) {
            fields(step.lift, ["from", "to"], at, "a lift");
            const lift = {};
            for (const key of ["from", "to"]) lift[key] = wholeWithin(step.lift[key], 0, CAPS.liftPoints, at, "a lift's " + key);
            if (result.place !== undefined) fail(at, "a lift raises him where he stands and names no place");
            if (result.hidden) fail(at, "a lift shows him rising and is not hidden");
            result.lift = lift;
          }
          if (step.ride !== undefined) {
            // One track by its name, or a list of 2...8 that may repeat a name, of which the event's slot picks one.
            if (Array.isArray(step.ride)) {
              list(step.ride, CAPS.rideTracks[0], CAPS.rideTracks[1], at, "a ride's tracks");
              result.ride = step.ride.map((track) => name(track, at, "ride"));
            } else {
              result.ride = name(step.ride, at, "ride");
            }
            if (result.place !== undefined) fail(at, "a ride starts at its track's first key and names no place");
            if (result.hidden) fail(at, "a ride shows him on the track and is not hidden");
            if (result.lift !== undefined) fail(at, "a ride keeps his feet on the track and lifts nobody");
          }
          if (step.carry !== undefined) {
            if (Array.isArray(step.carry)) {
              list(step.carry, 1, CAPS.carryNames, at, "a step's carried things");
              step.carry.forEach((thing) => name(thing, at, "a carried thing"));
            } else if (step.carry !== "skis" && step.carry !== "skisOnBack") {
              fail(at, show(step.carry) + " is not something he carries: skis, skisOnBack, or a list of the theme's carried things");
            }
            if (result.ride !== undefined) fail(at, "a ride has him on its track in its own pose, with nothing to carry");
            if (result.hidden) fail(at, "a hidden step has him out of sight, with nothing to carry");
            result.carry = Array.isArray(step.carry) ? step.carry.slice() : step.carry;
          }
          // Its mark in a script the alarm names; the reader holds the marks to their order and the script to its rules.
          if (step.alarm !== undefined) result.alarm = oneOf(step.alarm, ["lit", "held", "back"], at, "an alarm mark");
          // The step of the sending's script the gesture is made over; written only when true.
          if (step.send !== undefined && flag(step.send, at, "send")) result.send = true;
          return result;
        });
        const given = options === undefined ? {} : fields(options, ["schedules", "starts", "waits"], where, "a script's options");
        const schedules = given.schedules || [];
        if (!Array.isArray(schedules)) throw new TypeError(where + ": schedules is a list of kinds, not " + show(schedules));
        const waits = given.waits !== undefined && flag(given.waits, where, "waits");
        if (SIGNALLED.includes(scriptName)) {
          if (given.starts !== undefined) fail(where, scriptName + " runs from the signals and takes no starts");
          if (waits) fail(where, scriptName + " runs from the signals and does not wait");
          if (schedules.length > 0) fail(where, scriptName + " runs from the signals and names no schedule");
        } else if (given.starts !== undefined) {
          if (given.starts !== "tenth") fail(where, "a script starts on \"tenth\", not " + show(given.starts));
          if (schedules.length > 0) fail(where, "a script that starts on a tenth names no schedule");
        } else if (schedules.length > CAPS.scriptSchedules) {
          fail(where, "a script other than catch and grill names 1..." + CAPS.scriptSchedules + " schedules to start it, not " + schedules.length);
        }
        const script = {steps: out};
        if (schedules.length > 0) script.schedules = schedules.map((kind) => name(kind, where, "a schedule's kind"));
        // Written only when given, so a theme without one bakes to the bytes it did.
        if (given.starts !== undefined) script.starts = given.starts;
        if (waits) script.waits = true;
        doc.scripts[scriptName] = script;
        thingRows.things["script:" + scriptName] = chain;
      },

      // A layer, back to front in the order given: {name, kind, cadence, coarsens, params, items}. The
      // engine draws its own kinds from params; plates and sprites layers draw items; one man layer.
      layer(options) {
        const chain = chainHere();
        const where = "t.layer(" + (isObject(options) ? show(options.name) : "") + ")";
        fields(options, ["name", "kind", "cadence", "coarsens", "params", "items"], where, "a layer");
        if (doc.layers.length >= CAPS.layers) fail(where, "a doc has at most " + CAPS.layers + " layers");
        const layerName = name(options.name, where, "a layer's name");
        if (doc.layers.some((layer) => layer.name === layerName)) fail(where, show(layerName) + " is already a layer's name");
        const kind = oneOf(options.kind, ENGINE_KINDS.concat(THEME_KINDS), where, "a layer kind");
        const engine = ENGINE_KINDS.includes(kind);
        const cadence = wholeWithin(options.cadence, 0, 1440, where, "a cadence, in ticks,");
        if (kind === "man") {
          if (cadence !== 1) fail(where, "the man's layer is drawn every tick, at cadence 1");
          if (doc.layers.some((layer) => layer.kind === "man")) fail(where, "a second man layer; a scene has exactly one");
        }
        let coarsens = engine;
        if (options.coarsens !== undefined) {
          coarsens = flag(options.coarsens, where, "coarsens");
          if (!engine && coarsens) fail(where, "a " + kind + " layer never coarsens");
        }
        if (kind === "lights") {
          // A light's breath and fade move with the scene's seconds, so the layer is asked on a cadence.
          if (cadence === 0) fail(where, "a lights layer is asked on a cadence of 1...1440 ticks, not 0");
          if (options.params === undefined) fail(where, "a lights layer needs its lights, 1..." + CAPS.lights);
        }
        const layer = {name: layerName, kind, cadence, coarsens};
        if (options.params !== undefined) {
          if (!engine) fail(where, "a " + kind + " layer takes no params");
          layer.params = params(kind, options.params, where);
          // A light on a thing moves with it every tick, and pulses with the alarm's urgent light.
          if (kind === "lights" && cadence !== 1 && layer.params.lights.some((light) => light.on !== undefined)) {
            fail(where, "a lights layer with a light on a thing is drawn every tick, at cadence 1");
          }
        }
        if (kind === "plates" || kind === "sprites") {
          const items = options.items === undefined ? [] : options.items;
          if (!Array.isArray(items)) throw new TypeError(where + ": items is a list, not " + show(items));
          if (items.length > CAPS.itemsPerLayer) fail(where, "a layer has at most " + CAPS.itemsPerLayer + " items, not " + items.length);
          if (totals.items + items.length > CAPS.items) fail(where, "the doc's items pass " + CAPS.items + " here");
          // This layer's ids join the doc's only when the whole layer has passed.
          const ids = new Set();
          layer.items = items.map((raw, k) => {
            const id = isObject(raw) && typeof raw.id === "string" && raw.id.length > 0 ? " " + show(raw.id) : "";
            return item(raw, kind, where + " item " + k + id, ids);
          });
          if (kind === "sprites" && cadence !== 1 && layer.items.some((it) => it.track !== undefined || it.tracks !== undefined || it.door !== undefined || it.followsMan || it.alarmLight !== undefined)) {
            fail(where, "a layer with a tracked flipbook, a door, an item that follows the man or one in the alarm's light is drawn every tick, at cadence 1");
          }
          for (const id of ids) itemIds.add(id);
          totals.items += items.length;
        } else if (options.items !== undefined) {
          fail(where, "a " + kind + " layer has no items");
        }
        doc.layers.push(layer);
        thingRows.things["layer:" + layerName] = chain;
      },

      // The scene file: everything given so far, after the rules that need the whole doc.
      doc() {
        checkWhole();
        const out = {};
        for (const key of Object.keys(doc)) out[key] = doc[key];
        out.routine = doc.routine || [];
        // The text the bake writes: generate's result laid out by cozy.text, and a newline Bake adds. Parsed
        // back, it lays out to the same text, so its size is the file's.
        const text = docText(out);
        const bytes = utf8Length(text) + 1;
        if (bytes > CAPS.fileBytes) {
          const parts = Object.keys(doc.plates).map((key) => ["plate " + show(key), doc.plates[key]])
            .concat(Object.keys(doc.sprites).map((key) => ["flipbook " + show(key), doc.sprites[key]]))
            // Its share of the file: its own text, and the key and newline it stands after in the doc.
            .map(([label, value]) => {
              const own = docText(value);
              return [label, utf8Length(own) + label.length + 4];
            })
            .sort((a, b) => b[1] - a[1]).slice(0, 5)
            .map(([label, size]) => label + " " + size + " bytes");
          fail("t.doc()", "the scene file would be " + bytes + " bytes, more than the reader's " + CAPS.fileBytes +
            (parts.length > 0 ? "; the largest: " + parts.join(", ") : "") +
            "; a polygon point costs about 45 bytes, so fewer points, shapes or frames make it fit");
        }
        return JSON.parse(text);
      },
    };

    function anchorOf(at, where) {
      const anchor = {
        x: wholeWithin(at.x, -CAPS.coordinate, CAPS.coordinate, where, "x"),
        y: wholeWithin(at.y, -CAPS.coordinate, CAPS.coordinate, where, "y"),
        fromRight: at.fromRight === undefined ? false : flag(at.fromRight, where, "fromRight"),
      };
      return anchor;
    }

    function eventCondition(value, where) {
      if (value === undefined) return {};
      const keys = ["sun", "clearAtMost", "windBelow", "windAtLeast", "windAtMost", "dry", "months", "elevationAbove", "elevationBelow"];
      fields(value, keys, where, "a schedule's when");
      const out = {};
      for (const key of keys) {
        const v = value[key];
        if (v === undefined) continue;
        if (key === "sun") out.sun = oneOf(v, SUN_WHEN, where, "a time of the sun");
        else if (key === "dry") out.dry = flag(v, where, "dry");
        else if (key === "months") out.months = list(v, 0, 12, where, "months").map((m) => wholeWithin(m, 1, 12, where, "a month"));
        else out[key] = number(v, where, key);
      }
      return out;
    }

    function params(kind, value, where) {
      const allowed = kind === "sky" ? ["stops", "saturation"] : kind === "sea" ? ["lights"]
        : kind === "sun" ? ["radius", "pitch"] : kind === "moon" ? ["radius"] : kind === "stars" ? ["cell", "lineWidth"]
        : kind === "weather" ? ["lightning", "lands", "falls"]
        : kind === "beam" ? ["origin", "size", "asking", "done", "urgent", "lamp", "ray"]
        : kind === "fire" ? ["at", "when", "size", "smoke"]
        : kind === "smoke" ? ["at", "when", "size", "strength"]
        : kind === "lights" ? ["lights", "fade"]
        : kind === "eventsBehind" || kind === "eventsFront" ? ["ground", "without"] : [];
      fields(value, allowed, where, "a " + kind + " layer's params");
      const out = {};
      // A fire's or a smoke's place, the atoms it burns or rises by, its lighthouse unit in scene pixels, a smoke's
      // thickness, and the smoke a fire carries over it in its own layer, as a smoke layer's params.
      // Whether thunder shows lightning; left out, it does, as solar-clawd's does. The lines the rain lands hard on
      // and splashes, each between two anchors, any pixel each. And whether all that falls is snow, or real snow
      // falls as rain; left out, it falls as the weather says.
      if (kind === "weather") {
        if (value.lightning !== undefined) out.lightning = flag(value.lightning, where, "lightning");
        if (value.falls !== undefined) out.falls = oneOf(value.falls, ["snow", "rain"], where + " falls", "what a weather layer lets fall");
        if (value.lands !== undefined) {
          out.lands = list(value.lands, 0, CAPS.rainLands, where, "lands").map((land, k) => {
            const at = where + " lands " + k;
            fields(land, ["from", "to"], at, "a land");
            for (const end of ["from", "to"]) {
              if (!isObject(land[end])) throw new TypeError(at + ": " + end + " is a point {x, y, fromRight}, not " + show(land[end]));
            }
            const from = anchorOf(land.from, at + " from"), to = anchorOf(land.to, at + " to");
            if (from.x === to.x && from.y === to.y && from.fromRight === to.fromRight) {
              fail(at, "a land is a line between two points, not one point twice");
            }
            return {from, to};
          });
        }
        return out;
      }
      // Soft lights at places or on things, as the reader takes them (LightsParams.swift): each a place, or a hidden
      // thing and perhaps a point of its box; a colour, a reach in scene pixels, a strength, perhaps a share left at a
      // course's end, a breath and the atoms it shines by; and the seconds a light takes to turn. What needs the
      // thing itself (hidden, a course, the alarm's light) is checked with the whole doc. Each key is written only
      // when given, the place and the colour first, as they always were.
      if (kind === "lights") {
        if (value.fade !== undefined) out.fade = within(value.fade, 0, 30, where, "the lights' fade", " s");
        out.lights = list(value.lights, 1, CAPS.lights, where, "the lights").map((raw, k) => {
          const at = where + " light " + k;
          fields(raw, ["at", "on", "x", "y", "color", "radius", "strength", "end", "breath", "when"], at, "a light");
          if ((raw.at === undefined) === (raw.on === undefined)) fail(at, "a light stands at a place or on a thing: exactly one of at and on");
          const light = {};
          if (raw.at !== undefined) light.at = name(raw.at, at, "a light's at, its place");
          if (raw.on !== undefined) light.on = name(raw.on, at, "a light's on, the thing it stands on");
          if ((raw.x === undefined) !== (raw.y === undefined)) fail(at, "a light's x and y on its thing are both or neither");
          if (raw.x !== undefined) {
            if (raw.on === undefined) fail(at, "x and y are a point on the thing a light stands on, and it stands at a place");
            light.x = wholeWithin(raw.x, -CAPS.coordinate, CAPS.coordinate, at, "a light's x");
            light.y = wholeWithin(raw.y, -CAPS.coordinate, CAPS.coordinate, at, "a light's y");
          }
          if (raw.color !== undefined) light.color = color(raw.color, at);
          light.radius = within(raw.radius, 4, 64, at, "a light's radius", " scene pixels");
          light.strength = within(raw.strength, 0, 0.6, at, "a light's strength");
          if (raw.end !== undefined) {
            if (raw.on === undefined) fail(at, "a light's end is on a thing that runs its course, and it stands at a place");
            light.end = within(raw.end, 0, 1, at, "a light's end");
          }
          if (raw.on !== undefined && raw.when !== undefined) fail(at, "a light on a thing has no when: the thing's showing is its condition");
          if (raw.on === undefined && raw.color === undefined) fail(at, "a light at a place needs its colour, #rrggbb");
          if (raw.breath !== undefined) {
            const b = where + " light " + k + " breath";
            fields(raw.breath, ["seconds", "depth", "late"], b, "a breath");
            light.breath = {
              seconds: within(raw.breath.seconds, 4, 600, b, "a breath's seconds", " s"),
              depth: within(raw.breath.depth, 0, 1, b, "a breath's depth"),
            };
            if (raw.breath.late !== undefined) light.breath.late = within(raw.breath.late, 0, 1, b, "a breath's late");
          }
          if (raw.when !== undefined) light.when = engineCondition(raw.when, at + " when");
          return light;
        });
        return out;
      }
      if (kind === "fire" || kind === "smoke") {
        if (value.at !== undefined) out.at = name(value.at, where, "the " + kind + "'s place");
        if (value.when !== undefined) out.when = engineCondition(value.when, where + " when");
        if (value.size !== undefined) out.size = within(value.size, 2, 512, where, "the " + kind + "'s size");
        if (value.strength !== undefined) out.strength = within(value.strength, 0, 1, where, "the smoke's strength");
        if (value.smoke !== undefined) out.smoke = params("smoke", value.smoke, where + " smoke");
        return out;
      }
      // The sky's bodies, as the reader takes them (EngineParams.swift): a radius in sky units, the sun's finest
      // halftone pitch, the stars' cell and the constellations' thinnest line in scene pixels, and how far the sky is
      // pushed from its grey. Each left out is solar-clawd's.
      if (kind === "sun" || kind === "moon") {
        if (value.radius !== undefined) out.radius = within(value.radius, 0.5, 8, where, "the " + kind + "'s radius", " units");
        if (value.pitch !== undefined) {
          out.pitch = within(value.pitch, CAPS.screenPitch[0], CAPS.screenPitch[1], where, "the sun's pitch", " scene pixels");
        }
        return out;
      }
      if (kind === "stars") {
        if (value.cell !== undefined) out.cell = within(value.cell, 8, 256, where, "the stars' cell", " scene pixels");
        if (value.lineWidth !== undefined) {
          out.lineWidth = within(value.lineWidth, CAPS.lineWidth[0], CAPS.lineWidth[1], where, "the stars' line width", " scene pixels");
        }
        return out;
      }
      if (value.stops !== undefined) {
        list(value.stops, 1, CAPS.paletteStops, where, "the sky's stops");
        out.stops = value.stops.map((stop, k) => {
          const at = where + " sky stop " + k;
          fields(stop, ["elevation", "top", "middle", "horizon"], at, "a sky stop");
          return {
            elevation: number(stop.elevation, at, "an elevation"), top: color(stop.top, at), middle: color(stop.middle, at),
            horizon: color(stop.horizon, at),
          };
        });
        elevations(out.stops.map((stop) => stop.elevation), where + " sky");
      }
      if (value.saturation !== undefined) out.saturation = within(value.saturation, 0, 2, where, "the sky's saturation");
      if (value.lights !== undefined) {
        out.lights = list(value.lights, 1, CAPS.seaLights, where, "the sea's lights").map((light) => name(light, where, "a light's place"));
      }
      // Where the ground's events stand (the flag, the maypole), on the place's row; left out, 0.72 of the width.
      if (value.ground !== undefined) out.ground = name(value.ground, where, "the ground's place");
      // The ground's events the layer leaves out, each once; left out, it draws both.
      if (value.without !== undefined) {
        out.without = list(value.without, 0, GROUND_EVENTS.length, where, "the events left out").map((event, k, all) => {
          oneOf(event, GROUND_EVENTS, where, "one of the ground's events");
          if (all.indexOf(event) !== k) fail(where, "the layer leaves " + show(event) + " out once, not twice");
          return event;
        });
      }
      if (value.origin !== undefined) out.origin = name(value.origin, where, "the beam's origin");
      // The lantern's unit in scene pixels, and its light asked, done and urgent; each left out is the engine's.
      if (value.size !== undefined) out.size = within(value.size, 2, 512, where, "the beam's size");
      for (const light of ["asking", "done", "urgent"]) {
        if (value[light] !== undefined) out[light] = color(value[light], where + " " + light);
      }
      // The lantern's glass, filled with the light while it is on: {at, x, y, w, h}, a rect w × h scene pixels
      // whose top left is x, y from the place `at` (y down, as in a plate), or from the beam's origin without it.
      if (value.lamp !== undefined) {
        const lamp = fields(value.lamp, ["at", "x", "y", "w", "h"], where, "the beam's lamp");
        out.lamp = {};
        if (lamp.at !== undefined) out.lamp.at = name(lamp.at, where, "the lamp's place");
        for (const key of ["x", "y"]) out.lamp[key] = within(lamp[key], -512, 512, where, "the lamp's " + key);
        for (const key of ["w", "h"]) out.lamp[key] = within(lamp[key], 1, 512, where, "the lamp's " + key);
      }
      // Whether the ray and its flash turn about the origin, as Lighthouse's beam does; left out, they do. With false only
      // the lamp lights, steadily in the alarm's colour, as a window does, so it needs a lamp (ruling R51), unless the
      // alarm names a script, whose own things are the light: t.doc() holds that, once the alarm is known.
      if (value.ray !== undefined) out.ray = flag(value.ray, where, "ray");
      return out;
    }

    // One of a layer's items, as LayerItem: one visual for its layer's kind and one place to stand.
    function item(raw, layerKind, where, layerIds) {
      const keys = ["id", "plate", "sprite", "variants", "at", "anchor", "track", "schedule", "when", "count", "hidden", "door", "byMan", "followsMan", "fade", "playsOut", "runsItsCourse", "alarmLight", "tracks"];
      fields(raw, keys, where, "an item");
      const out = {id: name(raw.id, where, "an item's id")};
      if (itemIds.has(out.id) || layerIds.has(out.id)) fail(where, show(out.id) + " is already an item's id");
      layerIds.add(out.id);
      const shows = ["plate", "sprite", "variants"].filter((key) => raw[key] !== undefined).length;
      if (layerKind === "plates" && (raw.plate === undefined || shows !== 1)) fail(where, "an item in a plates layer shows a plate");
      if (layerKind === "sprites" && (raw.plate !== undefined || shows !== 1)) {
        fail(where, "an item in a sprites layer shows a sprite or variants, one of them");
      }
      if (raw.plate !== undefined) out.plate = name(raw.plate, where, "plate");
      if (raw.sprite !== undefined) out.sprite = name(raw.sprite, where, "sprite");
      if (raw.variants !== undefined) out.variants = variants(raw.variants, where + " variants");
      const tracked = raw.track !== undefined || raw.tracks !== undefined ? true : undefined;
      const stands = [raw.at, raw.anchor, tracked, raw.count, out.variants && out.variants.places].filter((v) => v !== undefined).length;
      if (stands !== 1) {
        fail(where, "an item stands at one of a place (at), an anchor, a track, a count's line or its variants' places; this one has " + stands);
      }
      if (layerKind === "plates" && tracked) fail(where, "plates stand still: a plate takes no track");
      if (layerKind === "plates" && raw.count !== undefined) fail(where, "plates stand still: a plate takes no count");
      if (raw.at !== undefined) out.at = name(raw.at, where, "at");
      if (raw.anchor !== undefined) out.anchor = anchorOf(fields(raw.anchor, ["x", "y", "fromRight"], where, "an anchor"), where + " anchor");
      if (raw.track !== undefined) out.track = name(raw.track, where, "track");
      // Instead of a track: the tracks a thing an alarm's script lets go takes in turn, so the things up at once
      // drift their own ways. That they end together, and the rest, is checked with the whole doc (the reader holds
      // what else it must be).
      if (raw.tracks !== undefined) {
        out.tracks = list(raw.tracks, 2, CAPS.aloft, where, "tracks taken in turn").map((track) => name(track, where, "a track"));
      }
      if (raw.schedule !== undefined) out.schedule = name(raw.schedule, where, "schedule");
      if (raw.when !== undefined) out.when = condition(raw.when, where);
      if (raw.count !== undefined) out.count = countOf(raw.count, where + " count");
      // Hidden until a script shows it; its flipbook then plays from its first frame at the start of the step that
      // shows it, looping.
      if (raw.hidden !== undefined) out.hidden = flag(raw.hidden, where, "hidden");
      // A door: the flipbook follows the man through the door at this place, the first place of a door edge, its
      // frame how far the door stands open (frame 0 shut, the last wide open).
      if (raw.door !== undefined) {
        if (layerKind !== "sprites" || out.sprite === undefined) fail(where, "a door swings a flipbook: a sprites item that shows a sprite");
        out.door = name(raw.door, where, "door");
      }
      // By the man: a hidden item whose anchor is an offset from where he is when the step that shows it begins (his
      // left edge, his feet), so what an event brings comes to him wherever he is.
      if (raw.byMan !== undefined && flag(raw.byMan, where, "byMan")) {
        if (!out.hidden) fail(where, "an item byMan is hidden until a script shows it, and stands where he is then");
        if (out.anchor === undefined) fail(where, "an item byMan stands at an anchor, its offset from his place");
        if (out.anchor.fromRight) fail(where, "an item byMan has an anchor from his left edge, not from the right");
        out.byMan = true;
      }
      // Following the man: it stands at his live spot every frame, its anchor an offset from his left edge and feet,
      // and is not drawn while he is out of sight. A schedule, a condition and hidden say when; variants pick what
      // (his spot replacing their places, so they have none, and no mirror); a door is refused, since it swings
      // where it stands.
      if (raw.followsMan !== undefined && flag(raw.followsMan, where, "followsMan")) {
        if (layerKind !== "sprites") fail(where, "an item that followsMan is a flipbook in a sprites layer");
        if (out.byMan) fail(where, "an item followsMan or stands byMan, one of them");
        if (out.door !== undefined) fail(where, "a door swings where it stands: an item that followsMan is no door");
        if (out.anchor === undefined) fail(where, "an item that followsMan stands at an anchor, its offset from his spot");
        if (out.anchor.fromRight) fail(where, "an item that followsMan has an anchor from his left edge, not from the right");
        out.followsMan = true;
      }
      // Fading toward the text's edge: opaque `solid` points right of it, nought `gone` of the text's width left of
      // it; a sprites item only, both numbers given. With no strip right of the text it does not fade.
      if (raw.fade !== undefined) {
        if (layerKind !== "sprites") fail(where, "a fade is for an item in a sprites layer");
        const f = fields(raw.fade, ["solid", "gone"], where, "a fade");
        if (f.solid === undefined || f.gone === undefined) fail(where, "a fade has solid and gone, both");
        within(f.solid, 0, 512, where, "a fade's solid", " points right of the text's edge");
        within(f.gone, 0, 0.5, where, "a fade's gone", " of the text's width");
        out.fade = {solid: f.solid, gone: f.gone};
      }
      // Playing out: when a script that shows or hides it is let go before its end (the alarm, a script that cuts in),
      // it goes on being shown and hidden on that script's clock until the script's time is out. Written only when
      // true; that a script shows or hides it is checked with the whole doc.
      if (raw.playsOut !== undefined && flag(raw.playsOut, where, "playsOut")) out.playsOut = true;
      // Running its course: its condition read as the step that shows it begins, and then shown to its end, however
      // the script ends. Written only when true; that a script shows it, and the rest, is checked with the whole doc
      // (the reader checks what else it must be).
      if (raw.runsItsCourse !== undefined && flag(raw.runsItsCourse, where, "runsItsCourse")) out.runsItsCourse = true;
      // The alarm's light: {done, urgent}, the palettes the thing is drawn in once done and when urgent; while a
      // question is asked it keeps its sprite's own. Written only when given; the reader holds the palettes to the
      // sprite's colours and the thing to a script the alarm names.
      if (raw.alarmLight !== undefined) {
        const light = fields(raw.alarmLight, ["done", "urgent"], where, "an alarm's light");
        out.alarmLight = {done: name(light.done, where, "the done palette"), urgent: name(light.urgent, where, "the urgent palette")};
      }
      return out;
    }

    // A count: {signal, from, to, max}, copies along the line from one place to another at the spots a full count
    // would have. While a script shows the item at a step not yet begun, or a catch waiting its turn shows it, its
    // newest copy (the last along the line) is held back: a catch's last step that shows the line's fish hangs the
    // new one there only once it is landed.
    function countOf(value, where) {
      fields(value, ["signal", "from", "to", "max"], where, "a count");
      const out = {signal: oneOf(value.signal, ["contextTenths", "stormAmount"], where, "a count's signal")};
      out.from = name(value.from, where, "from");
      out.to = name(value.to, where, "to");
      if (out.signal === "stormAmount") {
        if (value.max === undefined) fail(where, "a stormAmount count needs a max, 1..." + CAPS.stormMax);
        out.max = wholeWithin(value.max, 1, CAPS.stormMax, where, "a stormAmount count's max");
      } else if (value.max !== undefined) {
        fail(where, "a contextTenths count has 0...10 items and takes no max");
      }
      return out;
    }

    function variants(value, where) {
      fields(value, ["sprites", "stops", "slotSeconds", "salt", "places", "mirror"], where, "variants");
      if (!Array.isArray(value.sprites) || value.sprites.length < 2 || value.sprites.length > CAPS.variants) {
        fail(where, "variants are 2..." + CAPS.variants + " flipbooks, not " + (Array.isArray(value.sprites) ? value.sprites.length : show(value.sprites)));
      }
      const books = value.sprites.map((book) => name(book, where, "a flipbook's name"));
      if (!Array.isArray(value.stops) || value.stops.length < 1 || value.stops.length > CAPS.mixStops) {
        fail(where, "variants have 1..." + CAPS.mixStops + " stops, not " + (Array.isArray(value.stops) ? value.stops.length : show(value.stops)));
      }
      const stops = value.stops.map((stop, k) => {
        const at = where + " stop " + k;
        fields(stop, ["wind", "weights", "none"], at, "a stop");
        const wind = within(stop.wind, 0, 60, at, "a wind", " m/s");
        if (k > 0 && wind <= value.stops[k - 1].wind) fail(at, wind + " after " + value.stops[k - 1].wind + ": stops go up by wind");
        if (!Array.isArray(stop.weights) || stop.weights.length !== books.length) {
          fail(at, "one weight per flipbook: " + books.length + ", not " + (Array.isArray(stop.weights) ? stop.weights.length : show(stop.weights)));
        }
        const weights = stop.weights.map((w) => within(w, 0, CAPS.weight, at, "a weight"));
        const none = stop.none === undefined ? 0 : within(stop.none, 0, CAPS.weight, at, "none, a weight,");
        if (weights.reduce((a, b) => a + b, 0) + none <= 0) fail(at, "the weights and none sum to 0: nothing to pick from");
        return {wind, weights, none};
      });
      const out = {
        sprites: books, stops, slotSeconds: within(value.slotSeconds, 1, 60, where, "a slot", " s"),
        salt: wholeWithin(value.salt, 0, CAPS.salt, where, "a salt"),
      };
      if (value.places !== undefined) {
        out.places = list(value.places, 1, CAPS.mixPlaces, where, "variants' places").map((place) => name(place, where, "a place"));
      }
      // The places among `places` where the slot's flipbook is drawn turned left for right about its box's middle.
      if (value.mirror !== undefined) {
        const mirror = list(value.mirror, 0, CAPS.mixPlaces, where, "variants' mirror").map((place) => name(place, where, "a place"));
        if (out.places === undefined) fail(where, "mirror names some of the variants' places, and these variants have no places");
        for (const place of mirror) {
          if (!out.places.includes(place)) fail(where, show(place) + " is not one of the variants' places, which mirror names");
        }
        out.mirror = mirror;
      }
      return out;
    }

    // The rules that need the whole doc: what must be given, and every name resolving.
    function checkWhole() {
      const where = "t.doc()";
      if (doc.rim === null) fail(where, "no rim; give one with t.rim");
      if (doc.alarm === null) fail(where, "no alarm; give one with t.alarm");
      if (!doc.layers.some((layer) => layer.kind === "man")) fail(where, "no man layer; a scene has exactly one");
      const need = (map, key, what, by) => {
        if (key !== undefined && !has(map, key)) fail(where, by + " names no " + what + " " + show(key));
      };
      const needPlace = (key, by) => need(doc.places, key, "place", by);
      const kinds = dict();
      for (const kind of scheduleKinds) kinds[kind] = true;
      const ids = dict();
      for (const id of itemIds) ids[id] = true;

      for (const edge of doc.paths) {
        needPlace(edge.from, "the path from " + edge.from);
        needPlace(edge.to, "the path to " + edge.to);
        // A way in sight's far key lies on the other place's point: keys go right and down the screen from the place's
        // point, anchors count y up and x from their side.
        for (const [end, place, other] of [["from", edge.from, edge.to], ["to", edge.to, edge.from]]) {
          const way = edge.ways && edge.ways[end];
          if (way === undefined || !way.sight) continue;
          const by = "t.path(" + show(edge.from) + ", " + show(edge.to) + ") the way at " + place;
          const a = doc.places[place], b = doc.places[other];
          if (a.fromRight !== b.fromRight) fail(where, by + ": a way in sight joins two places anchored from the same side, and " + place + " and " + other + " are not");
          const dx = a.fromRight ? a.x - b.x : b.x - a.x, dy = a.y - b.y;
          const ends = [["first", "out", way.out[0]]].concat(way.into ? [["last", "into", way.into[way.into.length - 1]]] : []);
          for (const [which, what, key] of ends) {
            if (key.dx !== dx || key.dy !== dy) {
              fail(where, by + ": the " + which + " key of " + what + " in sight is at the other place's point, " + other + "'s, dx " + dx + " and dy " + dy + ", not " + key.dx + ", " + key.dy);
            }
          }
        }
      }
      // What uses each track: a ride, an item, the routine. Rigidity, an offset and a cut are a ride's, a key's script
      // the routine's, and a routine's key holds a frame of the pose it names.
      const ridden = dict(), moving = dict(), routed = dict(), keyed = dict();
      for (const scriptName of Object.keys(doc.scripts)) {
        for (const step of doc.scripts[scriptName].steps) for (const track of rides(step)) ridden[track] = true;
      }
      for (const layer of doc.layers) {
        for (const it of layer.items || []) for (const track of it.track !== undefined ? [it.track] : it.tracks || []) moving[track] = true;
      }
      for (const entry of doc.routine || []) if (entry.track !== undefined) routed[entry.track] = true;
      // The poses of the steps that ride each track: the pose in charge at a ride's key until a key names one.
      const riders = dict();
      for (const scriptName of Object.keys(doc.scripts)) {
        for (const step of doc.scripts[scriptName].steps) {
          if (step.pose === undefined) continue;
          for (const track of rides(step)) {
            if (!has(riders, track)) riders[track] = [];
            if (!riders[track].includes(step.pose)) riders[track].push(step.pose);
          }
        }
      }
      for (const trackName of Object.keys(doc.tracks)) {
        const by = "track " + show(trackName);
        const user = has(moving, trackName) ? "moves an item" : "is the routine's";
        let named = undefined;
        if (doc.tracks[trackName].rigid && (has(moving, trackName) || has(routed, trackName))) {
          fail(where, by + ": a rigid track keeps a ride's shape, and this track " + user);
        }
        doc.tracks[trackName].keys.forEach((key, k) => {
          const at = by + " key " + k;
          needPlace(key.place, by);
          if (key.pose !== undefined) named = key.pose;
          if (key.frame !== undefined && named === undefined && has(ridden, trackName) && has(riders, trackName)) {
            for (const rider of riders[trackName]) heldFrame(key.frame, rider, where + " " + at, "a key of a ride in its step's pose");
          }
          // A bare frame after a key that named a pose is a frame of that pose, as the reader holds it.
          if (key.frame !== undefined && key.pose === undefined && named !== undefined && has(ridden, trackName)) {
            heldFrame(key.frame, named, where + " " + at, "a key of a ride in the pose a key before it named");
          }
          if ((key.by !== undefined || key.jump || key.lift !== undefined) && (has(moving, trackName) || has(routed, trackName))) {
            fail(where, at + ": an offset, a cut or a height moves him on a ride, and this track " + user);
          }
          if (key.frame !== undefined && key.pose === undefined && has(routed, trackName)) {
            fail(where, at + ": a routine's key holds a frame of the pose it names, and this one names no pose");
          }
          if (key.script === undefined) return;
          keyed[key.script] = true;
          if (has(ridden, trackName) || has(moving, trackName)) {
            fail(where, at + ": a key starts a script on the routine's track only, and this track " + (has(ridden, trackName) ? "is ridden" : "moves an item"));
          }
          need(doc.scripts, key.script, "script", at);
          if (SIGNALLED.includes(key.script)) fail(where, at + ": " + key.script + " runs from the signals; a key cannot start it");
          if (doc.scripts[key.script].starts !== undefined) {
            fail(where, at + ": " + key.script + " starts on a tenth; a key starts a script that names none");
          }
          if ((doc.scripts[key.script].schedules || []).length > 0) {
            fail(where, at + ": " + key.script + " is started by its schedules; a key starts a script that names none");
          }
        });
      }
      for (const entry of doc.routine || []) {
        needPlace(entry.place, "routine entry " + show(entry.name));
        need(doc.tracks, entry.track, "track", "routine entry " + show(entry.name));
      }
      needPlace(doc.alarm.place, "the alarm");
      const beam = doc.layers.find((layer) => layer.name === doc.alarm.beamLayer);
      if (beam === undefined) fail(where, "the alarm names no layer " + show(doc.alarm.beamLayer));
      if (beam.kind !== "beam") fail(where, "the alarm's layer " + show(beam.name) + " is a " + beam.kind + " layer, not a beam");
      // The scripts the alarm names: started by the alarm alone, so neither a schedule nor a key is asked of them below.
      const alarmed = dict();
      for (const key of ["asking", "done"]) {
        need(doc.scripts, doc.alarm[key], "script", "the alarm's " + key);
        if (doc.alarm[key] !== undefined) alarmed[doc.alarm[key]] = true;
      }
      // The sending's script: started by a swarm alone, so neither a schedule nor a key is asked of it below, and
      // the only one whose steps carry the mark `send`; it marks exactly one.
      if (doc.send !== undefined) {
        need(doc.scripts, doc.send, "script", "t.send");
        const marks = doc.scripts[doc.send].steps.filter((step) => step.send).length;
        if (marks !== 1) fail(where, "t.send: the sending's script marks one step send; " + doc.send + " has " + marks);
      }
      for (const scriptName of Object.keys(doc.scripts)) {
        if (scriptName === doc.send) continue;
        doc.scripts[scriptName].steps.forEach((step, k) => {
          if (step.send) fail(where, "script " + show(scriptName) + " step " + k + ": a step's send mark is for the script t.send names");
        });
      }
      // Each script edge is a passage, held here as the reader holds it, each fault named by the edge's call and line.
      const passaged = dict();
      doc.paths.forEach((edge, k) => {
        if (edge.kind !== "script") return;
        const chain = thingRows.things["path:" + k] || [];
        const by = "t.path(" + show(edge.from) + ", " + show(edge.to) + ")" + (chain.length > 0 ? " at " + chain[0][0] + ":" + chain[0][1] : "");
        const foot = doc.places[edge.from], nest = doc.places[edge.to];
        if (foot.x !== nest.x || foot.y !== nest.y || foot.fromRight !== nest.fromRight) {
          fail(where, by + ": the passage keeps him at one pixel, so " + edge.from + " and " + edge.to + " have the same x, y and fromRight");
        }
        doc.paths.forEach((other, j) => {
          if (j !== k && (other.from === edge.to || other.to === edge.to)) {
            fail(where, by + ": " + edge.to + " is the nest of the passage, and no other edge reaches it; the path from " + other.from + " to " + other.to + " does");
          }
        });
        for (const role of ["into", "out", "outQuick"]) {
          const scriptName = edge.scripts[role];
          if (scriptName === undefined) continue;
          const played = by + " (" + role + ")";
          if (has(passaged, scriptName)) fail(where, played + ": " + scriptName + " is played by one passage in one way, and " + passaged[scriptName] + " plays it already");
          passaged[scriptName] = played;
          need(doc.scripts, scriptName, "script", played);
          const script = doc.scripts[scriptName];
          const said = played + ": " + scriptName + " is played on the passage";
          if (SIGNALLED.includes(scriptName)) fail(where, said + ", and runs from the signals; a passage plays a script of its own");
          if (script.schedules !== undefined) fail(where, said + " and names no schedule");
          if (script.starts !== undefined) fail(where, said + " and does not start on a tenth");
          if (script.waits) fail(where, said + " and does not wait");
          if (has(keyed, scriptName)) fail(where, said + "; no key of a track names it");
          if (has(alarmed, scriptName)) fail(where, said + "; the alarm does not name it");
          if (scriptName === doc.send) fail(where, said + "; it is the sending's script, which a swarm alone starts");
          for (const step of script.steps) {
            for (const key of Object.keys(step)) {
              if (!PASSAGE_STEP_KEYS.includes(key)) {
                fail(where, said + ", where he stands in sight in its own poses: a step of it takes " + PASSAGE_STEP_KEYS.join(", ") + ", and no " + key);
              }
            }
          }
          const total = script.steps.reduce((sum, step) => sum + step.seconds, 0);
          if (total > CAPS.passageSeconds + 1e-9) fail(where, said + " and lasts at most " + CAPS.passageSeconds + " s, not " + total + " s");
        }
      });
      for (const layer of doc.layers) {
        if (layer.kind !== "beam" || layer.params === undefined || layer.params.ray !== false) continue;
        // A state without a script of its own is lit by the beam alone.
        if (layer.params.lamp === undefined && (doc.alarm.asking === undefined || doc.alarm.done === undefined)) {
          fail(where, "layer " + show(layer.name) + ": a beam with no ray lights only its lamp, so it needs a lamp, unless the alarm names a script for the question and for done");
        }
      }
      if (doc.spots !== undefined) {
        needPlace(doc.spots.tea, "t.spots (the tea place)");
        for (const spot of doc.spots.rail || []) needPlace(spot.place, "t.spots (the rail)");
        for (const end of doc.spots.garden || []) needPlace(end, "t.spots (the garden)");
        needPlace(doc.spots.conjure, "t.spots (the conjuring place)");
      }
      // One script starts on a tenth: the catch, or one that says so; the reader refuses each after the first by name.
      const tenths = Object.keys(doc.scripts).sort().filter((scriptName) =>
        scriptName === "catch" || (!SIGNALLED.includes(scriptName) && doc.scripts[scriptName].starts === "tenth"));
      if (tenths.length > 1) fail(where, "one script starts on a tenth; " + tenths[0] + " and " + tenths[1] + " both do");
      for (const scriptName of Object.keys(doc.scripts)) {
        const script = doc.scripts[scriptName];
        const by = "script " + show(scriptName);
        for (const [k, step] of script.steps.entries()) {
          if (step.place === CARRIED_PLACE) {
            // The script's first carrying step chooses the run's thing, so only the things it names need a set-down place.
            const carrying = script.steps.slice(0, k + 1).find((before) => Array.isArray(before.carry));
            if (carrying === undefined) fail(where, by + ": " + CARRIED_WORDS.before);
            for (const thing of carrying.carry) {
              if (has(doc.carried || {}, thing) && doc.carried[thing].setDown === undefined) fail(where, by + ": " + CARRIED_WORDS.none(thing));
            }
          } else {
            needPlace(step.place, by);
          }
          for (const track of rides(step)) {
            need(doc.tracks, track, "track", by);
            if (doc.tracks[track].keys.length < 2) fail(where, by + " rides a track of one key, " + show(track) + "; a ride's track has at least two");
          }
          // The tracks of one list share their ticks, so what the ride shows is one set for all of them.
          const lengths = rides(step).map((track) => {
            const keys = doc.tracks[track].keys;
            return [track, keys[keys.length - 1].t - keys[0].t];
          });
          for (const [track, length] of lengths.slice(1)) {
            if (Math.abs(length - lengths[0][1]) > 1e-9) {
              fail(where, by + " step " + k + " rides " + show(lengths[0][0]) + " for " + lengths[0][1] + " s and " + show(track) + " for " + length + " s; the tracks of one step's list are of one length");
            }
          }
          for (const id of (step.show || []).concat(step.hide || [])) need(ids, id, "item", by);
          if (has(alarmed, scriptName) && step.carry !== undefined) fail(where, by + ": the alarm's script needs his hands, and step " + k + " carries");
        }
        if (!SIGNALLED.includes(scriptName) && script.starts === undefined && script.schedules === undefined && !has(keyed, scriptName) && !has(alarmed, scriptName) && !has(passaged, scriptName) && scriptName !== doc.send) {
          fail(where, by + " names no schedule and no key of the routine's track names it; a script other than catch and grill names 1..." +
            CAPS.scriptSchedules + " schedules to start it, or a key starts it");
        }
        for (const kind of script.schedules || []) need(kinds, kind, "schedule", by);
        // A script its schedules start lasts no longer than the shortest of their events.
        const events = doc.schedules.filter((s) => (script.schedules || []).includes(s.kind)).map((s) => s.seconds);
        const total = script.steps.reduce((sum, step) => sum + step.seconds, 0);
        if (events.length > 0 && total > Math.min(...events) + 1e-6) {
          fail(where, by + " lasts " + total + " s, longer than its shortest schedule's event, " + Math.min(...events) + " s");
        }
      }
      // An item that plays out plays out a script that shows or hides it.
      const scripted = dict();
      for (const scriptName of Object.keys(doc.scripts)) {
        for (const step of doc.scripts[scriptName].steps) {
          for (const id of (step.show || []).concat(step.hide || [])) scripted[id] = true;
        }
      }
      // A thing that runs its course starts at a step that shows it.
      const showing = dict();
      for (const scriptName of Object.keys(doc.scripts)) {
        for (const step of doc.scripts[scriptName].steps) {
          for (const id of step.show || []) showing[id] = true;
        }
      }
      for (const layer of doc.layers) {
        for (const it of layer.items || []) {
          if (it.playsOut && !has(scripted, it.id)) {
            fail(where, "item " + show(it.id) + ": an item plays out a script that shows or hides it, and no script shows or hides " + show(it.id));
          }
          if (it.runsItsCourse && !has(showing, it.id)) {
            fail(where, "item " + show(it.id) + ": a thing runs its course from the step that shows it, and no script shows " + show(it.id));
          }
        }
      }
      // The places a condition's at: and by: atoms name, each perhaps after not-.
      const needAtomPlaces = (when, by) => {
        for (const atom of when ? when.all : []) {
          const body = atom.startsWith("not-") ? atom.slice(4) : atom;
          if (body.startsWith("at:") || body.startsWith("by:")) needPlace(body.slice(3), by + " (its " + atom + ")");
        }
      };
      // A light on a thing stands on one box of a hidden item: no count's copies, no variants. Its end is for a thing
      // that runs its course, and its colour is its own, except on the alarm's light, whose colour is the alarm's.
      const checkLightOn = (light, by) => {
        let thing;
        for (const layer of doc.layers) for (const it of layer.items || []) if (it.id === light.on) thing = it;
        if (thing === undefined) fail(where, by + ": a light's on names no item " + show(light.on));
        if (!thing.hidden) fail(where, by + ": a light stands on a hidden thing a script shows, and " + show(light.on) + " is not hidden");
        if (thing.count !== undefined || thing.variants !== undefined) {
          fail(where, by + ": a light stands on a thing drawn in one box, and " + show(light.on) + " has a count or variants");
        }
        if (light.end !== undefined && !thing.runsItsCourse) {
          fail(where, by + ": a light's end is on a thing that runs its course, and " + show(light.on) + " does not");
        }
        if (thing.alarmLight !== undefined && light.color !== undefined) {
          fail(where, by + ": a light on " + show(light.on) + " has no color: its colour is the alarm's");
        }
        if (thing.alarmLight === undefined && light.color === undefined) {
          fail(where, by + ": a light on a thing needs its colour, #rrggbb, unless the thing is in the alarm's light");
        }
      };
      // A carried thing is a plate no layer's item draws, no larger than he holds that way, gripped at a pixel of
      // it; and a step carries only the theme's carried things.
      const drawnPlates = dict();
      for (const layer of doc.layers) for (const it of layer.items || []) if (it.plate !== undefined) drawnPlates[it.plate] = true;
      for (const id of Object.keys(doc.carried || {})) {
        const thing = doc.carried[id], by = "carried thing " + show(id);
        need(doc.plates, thing.plate, "plate", by);
        const plate = doc.plates[thing.plate];
        if (has(drawnPlates, thing.plate)) fail(where, by + ": a carried thing is drawn only in his hands, and a layer's item draws " + show(thing.plate));
        const most = thing.held === "arms" ? [12, 12] : [16, 14];
        // The plate it is held as, and the one it stands down as when it names one, each no larger than he holds.
        need(doc.plates, thing.down, "plate", by);
        for (const shown of thing.down === undefined ? [thing.plate] : [thing.plate, thing.down]) {
          const drawn = doc.plates[shown];
          if (drawn.width > most[0] || drawn.height > most[1]) {
            fail(where, by + ": a thing " + (thing.held === "arms" ? "held in his arms" : "he leads") + " is at most " + most[0] + " × " + most[1] +
              " pt, and " + show(shown) + " is " + drawn.width + " × " + drawn.height);
          }
        }
        if (thing.grip[0] >= plate.width || thing.grip[1] >= plate.height) {
          fail(where, by + ": a grip is a pixel of its plate, and " + thing.grip[0] + ", " + thing.grip[1] + " is outside " + show(thing.plate));
        }
        needAtomPlaces(thing.when, by);
        needPlace(thing.setDown, by);
      }
      for (const scriptName of Object.keys(doc.scripts)) {
        for (const step of doc.scripts[scriptName].steps) {
          if (!Array.isArray(step.carry)) continue;
          for (const thing of step.carry) need(doc.carried || {}, thing, "carried thing", "script " + show(scriptName));
        }
      }
      for (const layer of doc.layers) {
        const by = "layer " + show(layer.name);
        if (layer.params !== undefined) {
          for (const part of [layer.params, layer.params.smoke]) {
            if (part === undefined) continue;
            if (layer.kind === "fire" || layer.kind === "smoke") needPlace(part.at, by);
            needAtomPlaces(part.when, by);
          }
          needPlace(layer.params.origin, by);
          needPlace(layer.params.ground, by);
          if (layer.params.lamp !== undefined) needPlace(layer.params.lamp.at, by);
          for (const light of layer.params.lights || []) {
            if (layer.kind !== "lights") {
              needPlace(light, by);
              continue;
            }
            needPlace(light.at, by);
            needAtomPlaces(light.when, by);
            if (light.on !== undefined) checkLightOn(light, by);
          }
        }
        for (const it of layer.items || []) {
          const itemBy = by + " item " + show(it.id);
          need(doc.plates, it.plate, "plate", itemBy);
          need(doc.sprites, it.sprite, "flipbook", itemBy);
          needPlace(it.at, itemBy);
          needAtomPlaces(it.when, itemBy);
          need(doc.tracks, it.track, "track", itemBy);
          for (const track of it.tracks || []) need(doc.tracks, track, "track", itemBy);
          if (it.alarmLight !== undefined) {
            need(doc.palettes, it.alarmLight.done, "palette", itemBy);
            need(doc.palettes, it.alarmLight.urgent, "palette", itemBy);
          }
          need(kinds, it.schedule, "schedule", itemBy);
          const opens = (way) => way !== undefined && [...way.out, ...(way.into || [])].some((key) => key.open > 0);
          if (it.door !== undefined && !doc.paths.some((e) => (e.kind === "door" && e.from === it.door) ||
              (e.from === it.door && e.ways && opens(e.ways.from)) || (e.to === it.door && e.ways && opens(e.ways.to)))) {
            fail("t.doc()", itemBy + ": no door edge starts from " + show(it.door) +
              " and no way there opens; a door is at the first place of a door edge or where a way has a key with open above 0");
          }
          if (it.count !== undefined) {
            needPlace(it.count.from, itemBy);
            needPlace(it.count.to, itemBy);
          }
          if (it.variants !== undefined) {
            for (const book of it.variants.sprites) need(doc.sprites, book, "flipbook", itemBy);
            for (const place of it.variants.places || []) needPlace(place, itemBy);
          }
        }
      }
    }

    return Object.freeze(t);
  }

  // A way {out, into, clip, tucked} as SceneDocValidation.checkWay reads it; `label` names the edge and the place for a
  // message. `tucked` has the klump under his cap while it plays, so only his box must start outside the clip; it is
  // written only when true.
  function wayOf(value, label, where) {
    fields(value, ["out", "into", "clip", "tucked", "sight"], label, "a way");
    const tucked = value.tucked === undefined ? false : flag(value.tucked, label, "tucked");
    const sight = value.sight === undefined ? false : flag(value.sight, label, "sight");
    const clip = fields(value.clip, ["x", "y", "width", "height"], label, "a clip");
    const rect = {
      x: wholeWithin(clip.x, -CAPS.coordinate, CAPS.coordinate, label, "the clip's x"),
      y: wholeWithin(clip.y, -CAPS.coordinate, CAPS.coordinate, label, "the clip's y"),
      width: wholeWithin(clip.width, 1, CAPS.coordinate, label, "the clip's width"),
      height: wholeWithin(clip.height, 1, CAPS.coordinate, label, "the clip's height"),
    };
    const made = {out: wayKeys(value.out, "out", true, rect, label, tucked, sight)};
    if (value.into !== undefined) made.into = wayKeys(value.into, "into", false, rect, label, tucked, sight);
    made.clip = rect;
    if (tucked) made.tucked = true;
    if (sight) made.sight = true;
    return made;
  }

  // The keys of a way's `out` (`leaving`: the first outside the clip, the last at the place's point) or `into`. A way
  // in sight (`sight`) asks nothing of the clip: its far key lies on the other place's point (t.doc()).
  function wayKeys(keys, what, leaving, clip, label, tucked, sight) {
    list(keys, 1, CAPS.wayKeys, label, what + " keys");
    const made = keys.map((key, k) => {
      const at = label + " " + what + " key " + k;
      fields(key, ["t", "dx", "dy", "pose", "facingRight", "open"], at, "a key");
      const time = number(key.t, at, "t");
      if (Math.abs(time * 24 - Math.round(time * 24)) > 1e-6) fail(at, "t " + time + " is not a whole number of ticks, 24 a second");
      const out = {
        t: time, dx: wholeWithin(key.dx, -CAPS.coordinate, CAPS.coordinate, at, "dx"), dy: wholeWithin(key.dy, -CAPS.coordinate, CAPS.coordinate, at, "dy"),
        pose: key.pose === undefined ? "walk" : pose(key.pose, at), facingRight: flag(key.facingRight, at, "facingRight"),
        open: key.open === undefined ? 0 : within(key.open, 0, 1, at, "open"),
      };
      if (out.dx % MAN_GRID !== 0 || out.dy % MAN_GRID !== 0) {
        fail(at, "dx " + out.dx + " and dy " + out.dy + " are off the man's grid; keys lie on whole multiples of " + MAN_GRID);
      }
      return out;
    });
    const first = made[0], last = made[made.length - 1];
    if (first.t !== 0) fail(label, "the first key of " + what + " is at t 0, not " + first.t);
    const atPoint = leaving ? last : first;
    if (atPoint.dx !== 0 || atPoint.dy !== 0) {
      fail(label, "the " + (leaving ? "last" : "first") + " key of " + what + " is at the place's point, dx 0 and dy 0, not " + atPoint.dx + ", " + atPoint.dy);
    }
    if (last.t > CAPS.waySeconds) fail(label, what + " takes at most " + CAPS.waySeconds + " s, not " + last.t);
    for (let k = 1; k < made.length; k++) {
      const before = made[k - 1], now = made[k];
      if (now.t <= before.t) fail(label, what + " key " + k + ": " + now.t + " after " + before.t + ": keys go up in t");
      const moved = Math.hypot(now.dx - before.dx, now.dy - before.dy) / Math.round((now.t - before.t) * 24);
      if (moved > WAY_STEP + 1e-6) fail(label, what + " key " + k + ": he moves " + Math.round(moved * 100) / 100 + " pt a tick, more than " + WAY_STEP + " pt a tick");
    }
    // His box at the key (23 wide from dx, 22 tall up from dy), grown 16 up for the klump on his cap unless the way
    // tucks it under the cap, and the clip x ..< x + width, y ..< y + height.
    const outside = leaving ? first : last;
    const rise = tucked ? 0 : WAY_KLUMP_RISE;
    if (!sight && outside.dx < clip.x + clip.width && outside.dx + MAN_BOX.width > clip.x &&
        outside.dy - MAN_BOX.height - rise < clip.y + clip.height && outside.dy > clip.y) {
      fail(label, "the " + (leaving ? "first" : "last") + " key of " + what + " leaves him" + (tucked ? "" : " or the klump on his cap") + " inside the clip; he starts out of sight");
    }
    return made;
  }

  // A halftone screen for a shape: dots `pitch` scene pixels apart (3...64), turned by `angle` degrees
  // (−90...90), covering `level` (0...1) of the area; with a ramp {x0, y0, x1, y1, to} the level goes
  // from `level` at (x0, y0) to `to` at (x1, y1). Above half the dots become holes between where the dots
  // were, the two meeting as a checkerboard at half, so a ramp across it runs on. The only way to tone a plate.
  function screen(pitch, angle, level, ramp) {
    const value = {pitch, angle, level};
    if (ramp !== undefined) value.ramp = ramp;
    return screenOf(value, "cozy.screen(" + show(pitch) + ", " + show(angle) + ", " + show(level) + ")");
  }

  // SlotHash.hash, bit for bit: the low 32 bits of `n`, mixed.
  function hash(n) {
    if (!Number.isSafeInteger(n)) throw new TypeError("cozy.hash: n is a whole number within ±(2^53 − 1), not " + show(n));
    let x = Math.imul(n | 0, 0x2c1b3c6d) >>> 0;
    x = (x ^ (x >>> 12)) >>> 0;
    x = Math.imul(x, 0x297a2d39) >>> 0;
    return (x ^ (x >>> 15)) >>> 0;
  }

  // SlotHash.rand: a repeatable number in [0, 1) for a seed.
  function rand(n) {
    return hash(n) / 4294967296;
  }

  // The man's hands and eyes, which the bake gives from his sheet before this file runs: per pose a list of frames,
  // each {front, back, eyes} as [x, y] in pixels of his 23 × 22 box (origin top left, y down), facing right.
  const MAN_POINTS = globalThis.COZY_MAN_POINTS;
  if (!isObject(MAN_POINTS)) throw new Error("cozy.js: the bake gives COZY_MAN_POINTS, the man's hands and eyes");
  const MAN_POINT_KINDS = ["front", "back", "eyes"];

  // The tracks a baked step may ride: its one, or each of its list; none for a step that rides none.
  function rides(step) {
    return step.ride === undefined ? [] : Array.isArray(step.ride) ? step.ride : [step.ride];
  }

  // A frame a step or a key holds: one of the frames of `poseName` in his sheet, or, with no pose named (a ride's
  // key), a whole number from 0 here; checkWhole then holds it to the pose a key before it named, or the riding steps'.
  function heldFrame(frame, poseName, where, owner) {
    if (poseName === undefined) {
      whole(frame, where, "a frame");
      if (frame < 0) fail(where, "a frame is 0 or more, not " + frame);
      return frame;
    }
    const count = Math.max(MAN_POINTS[poseName].length, 1);
    whole(frame, where, "a frame");
    if (frame < 0 || frame >= count) fail(where, owner + " holds a frame of " + poseName + ", 0..." + (count - 1) + ", not " + frame);
    return frame;
  }

  // Where the man's front hand, back hand or eyes are in a frame of a pose, as [x, y] in pixels of his box; facing
  // left the box mirrors about its middle, x' = 22 − x, as the engine draws him. A theme holds its props there.
  function manPoint(pose, frame, which, facingRight) {
    const where = "cozy.manPoint(" + show(pose) + ", " + show(frame) + ", " + show(which) + ")";
    if (!POSES.includes(pose)) fail(where, "the pose is one of " + POSES.join(", "));
    const frames = MAN_POINTS[pose];
    if (!Number.isInteger(frame) || frame < 0 || frame >= frames.length) {
      fail(where, "the frame is a whole number from 0 to " + (frames.length - 1) + " for " + pose);
    }
    if (!MAN_POINT_KINDS.includes(which)) fail(where, "the point is one of " + MAN_POINT_KINDS.join(", "));
    const point = frames[frame][which];
    if (point === undefined) fail(where, pose + "'s frame " + frame + " has no " + which);
    if (typeof facingRight !== "boolean") fail(where, "facingRight is true or false, not " + show(facingRight));
    return facingRight ? [point[0], point[1]] : [22 - point[0], point[1]];
  }

  // The heights his frames are drawn for, in scene pixels over the floor he stands on: the tea rail, the rail he gazes
  // at the stars from, and the table. A theme draws its rail and table to these and says so in `t.spots`.
  const REACH = globalThis.COZY_REACH;
  if (!isObject(REACH)) throw new Error("cozy.js: the bake gives COZY_REACH, the heights his frames are drawn for");
  const reach = Object.freeze({teaRail: REACH.teaRail, starRail: REACH.starRail, teaTable: REACH.teaTable});

  // His frames by heading and lean, which the bake gives from ManHeadings: per pose a list of {frame, heading, lean},
  // heading in degrees on the screen as the frame is drawn facing right (0 straight down toward the viewer, positive
  // toward the screen's right) and lean -2...2, positive to the screen's right; empty for a pose without them. And the
  // frames of `ski` outside that table, which a theme names (ManSki: the tuck, the air, the landing, the pole push, the
  // stop, the lift's, the binding's, the poles', the snow's and the eave's), with `rodTop`, the pixel of his box facing
  // right where the lift's rod ends, which the theme's hanger reaches down to; and `skiCarry`'s (ManSkiCarry: the walk,
  // standing, the turn, and the wall's); `skiBack`'s (ManSkiBack: the walk, standing, the turn with the load on his
  // back, and the hand-overs that put it there and take it off); and `hold`'s and `lead`'s (ManHold, ManLead: the walk,
  // standing and the turn).
  const HEADINGS = globalThis.COZY_HEADINGS;
  if (!isObject(HEADINGS) || !isObject(HEADINGS.table) || !isObject(HEADINGS.skiFrame)
    || !isObject(HEADINGS.skiCarryFrame) || !isObject(HEADINGS.skiBackFrame) || !isObject(HEADINGS.holdFrame)
    || !isObject(HEADINGS.leadFrame)) {
    throw new Error("cozy.js: the bake gives COZY_HEADINGS, the man's frames by heading and lean");
  }
  function headings(pose) {
    if (!POSES.includes(pose)) fail("cozy.headings(" + show(pose) + ")", "the pose is one of " + POSES.join(", "));
    return (HEADINGS.table[pose] || []).map((row) => ({frame: row.frame, heading: row.heading, lean: row.lean}));
  }
  const skiFrame = {};
  for (const name of Object.keys(HEADINGS.skiFrame)) {
    const v = HEADINGS.skiFrame[name];
    skiFrame[name] = isObject(v) ? Object.freeze({x: v.x, y: v.y}) : v;
  }
  Object.freeze(skiFrame);
  const skiCarryFrame = Object.freeze(Object.assign({}, HEADINGS.skiCarryFrame));
  const skiBackFrame = Object.freeze(Object.assign({}, HEADINGS.skiBackFrame));
  const holdFrame = Object.freeze(Object.assign({}, HEADINGS.holdFrame));
  const leadFrame = Object.freeze(Object.assign({}, HEADINGS.leadFrame));

  // A glyph theme (format 2): a grid of cells (3 × 3 pt unless the canvas's `cell` says otherwise), each holding one
  // mark in one ink, counted from the window's right edge and the canvas's anchor. A theme may list densities, each the
  // whole theme in a finer grid, and the bake runs the source once a density: g.density says which, and g and a frame's
  // f say that density's columns and rows and where its cells lie in points (R4). A theme that names its characters
  // (`chars`) is run twice, first to ask for them and then knowing them as g.chars, and a put, a tone's step or a grid
  // particles field may be one of them (R5, R11). cozy.glyphs gives a builder; its layers' draw functions put marks
  // and shades in cells, and g.doc() returns the head the reader takes (GlyphFile) with every layer's cells as bytes, which the bake checks
  // and writes. Caps, signals and the rules that need the whole theme are the reader's: the bake reads its own output
  // back and refuses with the reader's line.

  // GlyphMark's raw values.
  const GLYPH_MARKS = {dot: 1, dash: 2, bar: 3, long: 4, slash: 5, backslash: 6, lens: 7, square: 8, ring: 9};
  const GLYPH_SIDES = ["both", "rising", "setting"];
  const GLYPH_ANCHORS = ["top", "middle", "bottom"];
  const GLYPH_GROUNDS = ["soft", "hard"];
  // The ticks a second, one clock for every layer, and the most ticks a frame may be held.
  const GLYPH_TICKS = 24, GLYPH_EVERY = 4;
  // The canvas's caps (GlyphCaps.columns, .rows), which a cell's 7 and 9 bits hold.
  const GLYPH_COLUMNS = 128, GLYPH_ROWS = 512;
  // A theme's forms (GlyphForm), the strip's first; a screen canvas's columns (GlyphCaps.screenColumns), the cells of
  // density 1 a screen canvas holds for each of its area factor (.cellsAnArea) and the most that factor may be
  // (.largestArea); and the seconds a loop in a screen form may play (.screenLoopTicks).
  const GLYPH_FORMS = ["strip", "screen"];
  const GLYPH_SCREEN_COLUMNS = 768, GLYPH_AREA_CELLS = 65536, GLYPH_LARGEST_AREA = 768 * 512 / 65536;
  const GLYPH_SCREEN_LOOP_SECONDS = 300;
  // The most steps in a tone's ramp and particles in a field (GlyphCaps.rampSteps, .particles).
  const GLYPH_RAMP = 8, GLYPH_PARTICLES = 512;
  // A grid particle's places a tick, its sway's reach in cells and its sway's period in seconds (GlyphCaps.tail,
  // .swayAmount, .swayPeriod).
  const GLYPH_TAIL = 4, GLYPH_SWAY = [0, 16], GLYPH_SWAY_PERIOD = [0.5, 120];
  // A waves field's drops (GlyphCaps.dropRate, .dropLife, .dropSpeed, .dropWavelength, .dropStrength) and the most
  // rings one place of the water may hold at once (GlyphCaps.ringsAPlace).
  const GLYPH_DROPS = {rate: [0, 200], life: [0.2, 4], speed: [1, 40], wavelength: [1, 12], strength: [0, 8]};
  const GLYPH_RINGS = 4;
  // The glow's bounds (GlyphCaps.nearReach, .wideReach, .glowGain, .haze, .emitStrength): reaches in points.
  const GLYPH_REACH = {near: [3, 16], wide: [16, 64]}, GLYPH_GAIN = 16, GLYPH_EMIT = 4;
  const GLYPH_REACHES = ["near", "wide"];
  // The marks a free mark may be (GlyphFreeMark.marks), and the largest it may be in points (GlyphCaps.freeMarkPoints).
  const GLYPH_FREE_MARKS = ["dot", "lens", "square", "ring"], GLYPH_FREE_POINTS = 32;
  // The grains a free particles field may have (GlyphCaps.grains).
  const GLYPH_GRAINS = 4096;
  // Point clouds, as GlyphCaps holds them: the points of a cloud of dots, of a theme's clouds of dots together and of
  // its clouds gathered, in characters and in tone, together (one of which may hold them all; a cloud's shining points,
  // in any kind, are at most a cloud of dots' points), where an either group counts its largest member (R16), a point's step, the camera's bounds (every coordinate within ±reach, the least
  // distance from eye to look, the most of the view's |y|, the field of view in degrees), the calm's bounds in ticks (a turn takes at least 30 s, a sway and a drift at least
  // 12 s, a sway is at most 8 degrees to each side, a drift at most a tenth of the distance to what it looks at), a
  // light's reach and least length, the fog's start and length, `sizeAt`, and a point's size in points (an eighth to
  // 31.875, kept to the nearest eighth).
  const GLYPH_CLOUD_POINTS = 32768, GLYPH_CLOUDS_THEME = 65536, GLYPH_CHAR_CLOUDS_THEME = 524288;
  const GLYPH_CLOUD_UNIT = [1 / 4096, 1 / 64];
  const GLYPH_CLOUD_REACH = 512, GLYPH_CLOUD_LOOK = 0.25, GLYPH_CLOUD_STEEP = 0.98, GLYPH_CLOUD_FOV = [10, 100];
  const GLYPH_TURN_TICKS = [720, 86400], GLYPH_SWING_TICKS = [288, 86400], GLYPH_SWAY_DEGREES = 8, GLYPH_DRIFT_SHARE = 0.1;
  const GLYPH_CLOUD_LIGHT_REACH = 1000, GLYPH_CLOUD_LIGHT_LENGTH = 0.001;
  const GLYPH_CLOUD_FOG_START = [0, 1024], GLYPH_CLOUD_FOG_LENGTH = [0.01, 1024], GLYPH_CLOUD_SIZE_AT = [0.01, 1024];
  // A material: what its points' light is multiplied by (GlyphCaps.cloudCharGain), and its gain and dim when the
  // theme does not say; and the materials a theme may have, which the five bits of a cloud point name
  // (GlyphCaps.materials).
  const GLYPH_CLOUD_CHAR_GAIN = [0.01, 64], GLYPH_CLOUD_GAIN = 1, GLYPH_CLOUD_DIM = 0.4, GLYPH_MATERIALS = 32;
  const GLYPH_CLOUD_SIZE = [0.125, 31.875], GLYPH_CLOUD_STEPS = 32767;
  // What a theme's clouds may cover in square points at the points' own size, a shining point nine times its area
  // for its halo and a point gathered (in characters or in tone) that does not shine nothing, an either group counting
  // its largest member (GlyphCaps.cloudArea).
  const GLYPH_CLOUD_AREA = 576000;
  // The bake gives the ticks a picture shows as COZY_GLYPH_TICKS, [first, last]: a loop then draws only the frames
  // those ticks show, and its others are empty. Never for a file that ships.
  const GLYPH_SHOWN = Array.isArray(globalThis.COZY_GLYPH_TICKS) ? globalThis.COZY_GLYPH_TICKS : null;
  // A theme's densities, as GlyphCaps holds them: at most four, the first 1, rising, none over 4, each giving a whole
  // number of columns and rows (within 10⁻⁶ of one); a cell's side in whole points (GlyphCaps.cellSide); and the cells
  // a loop's or a clip's frame may draw in density 1 (GlyphCaps.cellsAFrame), d² times that in density d: each layer's
  // here, and the reader's over the stack, a frame counting the largest member of an either group (R16).
  const GLYPH_DENSITIES = 4, GLYPH_DENSEST = 4, GLYPH_CELL_SIDE = [2, 8], GLYPH_FRAME_CELLS = 8000;
  // Tone (R1, R2, R15), as GlyphCaps holds it: the tone cells a side of the canvas's cell may hold (GlyphCaps.tones),
  // a tone layer's steps in tone cells (.toneSteps); a surface's bounds, the inks of its ramp (.toneRamp), its grains in
  // points (.toneGrains), its takes (.toneTakes), its gloss's strength and tightness (.glossStrength, .glossTightness)
  // and its thresholds (GlyphSurface.Threshold); the surfaces a theme may have, which a tone cell's six bits name
  // (.surfaces); the tone cells a tone loop's or clip's frame may draw in density 1 (.toneCellsAFrame), d² times that in
  // density d (each layer's here, and the reader's over the stack, an either group's largest member); the ticks a clip
  // in tone plays (.toneClipTicks); and the bytes the plates of a theme's tone stills and parts may take in density 1
  // (.tonePlateBytes), eight a tone cell of the canvas a plate, d² times that in density d, every member of a group
  // counted, since each is held.
  const GLYPH_TONES = [1, 2, 4], GLYPH_TONE_STEPS = [1, 2, 4], GLYPH_TONE_RAMP = [2, 8], GLYPH_TONE_GRAINS = [0.5, 1, 2];
  const GLYPH_TONE_TAKES = 4, GLYPH_GLOSS_STRENGTH = 4, GLYPH_GLOSS_TIGHTNESS = [1, 64], GLYPH_THRESHOLDS = ["bayer", "blue"];
  const GLYPH_SURFACES = 64, GLYPH_TONE_FRAME_CELLS = 32000, GLYPH_TONE_CLIP_TICKS = 60 * 24;
  const GLYPH_TONE_PLATE_BYTES = 64 * 1048576;
  // Numbers and events (R23, R24, R26), as the engine knows them: the numbers a follow or an `in:` atom may name
  // (GlyphNumber) and those of them that are the world's alone, the same in every window (GlyphNumber.isWorlds); the
  // events the engine gives (GlyphEvent); the words of the engine's a theme's own event may not take (the lowercase
  // atoms, events and counts GlyphConditions.knows takes); a theme's event's slot in seconds (GlyphCaps.eventEvery);
  // what a layer's follow may move (GlyphFollowTarget); a follow's points (.followPoints), its inertia in seconds
  // (.followInertia) and a pulse's seconds (.pulseSeconds); and the tone layers a theme may move (.movedToneLayers).
  const GLYPH_NUMBERS = ["worked", "waited", "activity", "moonlight", "moonPhase", "moonBearing", "moonElevation",
    "weekday", "wind", "cover", "commits", "contextTenths", "agents", "progress", "quiet", "reset", "sessions",
    "sessionsWorking", "sessionsAsking", "sessionsDone", "sessionsFailed", "background", "steps", "stepsDone",
    "sunLatitude", "sunLongitude", "sunBearing", "sunElevation", "moonLatitude", "moonLongitude", "starsLongitude",
    "season", "placeLatitude", "placeLongitude", "kp", "issLatitude", "issLongitude", "hubbleLatitude",
    "hubbleLongitude", "tiangongLatitude", "tiangongLongitude", "mercuryLatitude", "mercuryLongitude", "venusLatitude",
    "venusLongitude", "marsLatitude", "marsLongitude", "jupiterLatitude", "jupiterLongitude", "saturnLatitude",
    "saturnLongitude"];
  const GLYPH_WORLDS_NUMBERS = ["moonlight", "moonPhase", "moonBearing", "moonElevation", "wind", "cover",
    "sunLatitude", "sunLongitude", "sunBearing", "sunElevation", "moonLatitude", "moonLongitude", "starsLongitude",
    "season", "placeLatitude", "placeLongitude", "kp", "issLatitude", "issLongitude", "hubbleLatitude",
    "hubbleLongitude", "tiangongLatitude", "tiangongLongitude", "mercuryLatitude", "mercuryLongitude", "venusLatitude",
    "venusLongitude", "marsLatitude", "marsLongitude", "jupiterLatitude", "jupiterLongitude", "saturnLatitude",
    "saturnLongitude"];
  const GLYPH_EVENTS = ["commit", "tenth", "welcome", "typed", "meteor", "meteorBelow", "newDay", "interrupted",
    "stepDone", "resumed"];
  const GLYPH_ENGINE_WORDS = ["asking", "urgent", "done", "working", "compacting", "agents", "beckon", "day", "dark",
    "wet", "rain", "snow", "storm", "aurora", "commit", "tenth", "welcome", "typed", "meteor", "meteorBelow", "commits",
    "failed", "limited", "stalled", "planned", "interrupted", "resumed", "sessions", "background", "steps", "iss",
    "hubble", "tiangong"];
  const GLYPH_EVENT_EVERY = [30, 86400];
  const GLYPH_FOLLOW_TARGETS = ["cover", "lift", "emit", "light", "gloss", "front", "count", "pick", "points", "column", "row",
    "turn", "tilt", "lightElevation"];
  // The targets a cloud follows in degrees, any finite value, which the engine folds.
  const GLYPH_ANGLE_TARGETS = ["turn", "tilt", "lightElevation"];
  const GLYPH_FOLLOW_POINTS = [2, 8], GLYPH_FOLLOW_INERTIA = [0, 600], GLYPH_PULSE_SECONDS = [0.1, 600];
  const GLYPH_MOVED_TONE_LAYERS = 15;
  // A density's cells lie in tiles of 128 × 512 (GlyphTiles), a cell's column and row its place within its tile.
  const GLYPH_TILE_COLUMNS = 128, GLYPH_TILE_ROWS = 512;
  // The bake gives the scale it wants the theme for as COZY_GLYPH_WANTED, and the theme is built at the densest of its
  // densities not over it, as GlyphFit.density picks one; 1 without it.
  const GLYPH_WANTED = typeof globalThis.COZY_GLYPH_WANTED === "number" && Number.isFinite(globalThis.COZY_GLYPH_WANTED)
    ? globalThis.COZY_GLYPH_WANTED : 1;
  // The bake gives the form it wants the theme for as COZY_GLYPH_FORM, "strip" or "screen"; without it the theme is
  // built in the first form it has, the strip before the screen. A form the theme does not have is refused by an
  // error whose message begins with this marker and goes on with {asked, has} as JSON, which the bake reads.
  const GLYPH_FORM = typeof globalThis.COZY_GLYPH_FORM === "string" ? globalThis.COZY_GLYPH_FORM : null;
  const GLYPH_NO_FORM = "COZY_NO_FORM ";
  const TWO_32 = 4294967296;
  // A theme's characters (R5, R15): at most 64 (GlyphCaps.chars), and a cell's mark when it is one (GlyphMark.char),
  // its size then the character's place in the set. A theme asks for them by throwing an error whose message begins
  // with the marker and goes on with {set, cell} as JSON; the bake draws them and runs the source again with
  // COZY_GLYPH_CHARS, {asked, set, cell, shapes, covers}.
  const GLYPH_CHARS = 64, GLYPH_CHAR = 10, GLYPH_WANTS = "COZY_WANTS_CHARS ";
  // A flap's flips and its stagger at most (g.flap).
  const GLYPH_FLIPS = 48, GLYPH_STAGGER = 2;

  // The characters a theme names in `chars`, counted by code point: 1 to 64 of them, each once, none a control
  // character (U+0000...U+001F, U+007F...U+009F) or half of a pair, as GlyphChars.problem holds them.
  function charSet(value, where) {
    if (typeof value !== "string") {
      fail(where, "chars is a string of the theme's characters, or true for the standard ones, not " + show(value));
    }
    const list = Array.from(value);
    if (list.length === 0) fail(where, "chars has no character; a theme with chars has at least one");
    if (list.length > GLYPH_CHARS) {
      fail(where, "chars has " + list.length + " characters, over the " + GLYPH_CHARS + " a theme may have");
    }
    const seen = new Set();
    list.forEach((ch, i) => {
      const code = ch.codePointAt(0), hex = "U+" + code.toString(16).toUpperCase().padStart(4, "0");
      if (code <= 0x1f || (code >= 0x7f && code <= 0x9f)) {
        fail(where, "chars: character " + i + " is a control character, " + hex);
      }
      if (code >= 0xd800 && code <= 0xdfff) fail(where, "chars: character " + i + " is half of a pair, " + hex);
      if (seen.has(ch)) fail(where, "chars: " + show(ch) + " (" + hex + ") is there twice");
      seen.add(ch);
    });
    return value;
  }

  // A name as the reader takes one: 1 to 40 of a-z, 0-9 and -.
  function glyphName(value, where, what) {
    text(value, where, what);
    let ok = value.length >= 1 && value.length <= 40;
    for (const ch of value) if (!((ch >= "a" && ch <= "z") || (ch >= "0" && ch <= "9") || ch === "-")) ok = false;
    if (!ok) fail(where, what + " " + show(value) + " is 1 to 40 of a-z, 0-9 and -");
    return value;
  }

  // A share 0...1 as one of the cell's `steps` + 1 steps.
  function steps(value, count, where, what) {
    return Math.round(within(value, 0, 1, where, what) * count);
  }

  // A mark's size, 0...63, from what a put, a tone's step or a particles field gives: `size` 0...1, 1 when not given;
  // for a lens instead its `angle` in radians (counter-clockwise on screen from lying flat, -2π...2π, 0 when not
  // given) to the nearest sixteenth of a half turn in the low four bits, and its `weight` 0...3 (1 when not given) in
  // the high two, as GlyphMark.lensSize makes it.
  function glyphSize(given, mark, where) {
    if (mark !== GLYPH_MARKS.lens) {
      if (given.angle !== undefined || given.weight !== undefined) {
        fail(where, "angle and weight belong to a lens, not a " + given.mark);
      }
      return given.size === undefined ? 63 : steps(given.size, 63, where, "a size");
    }
    if (given.size !== undefined) fail(where, "a lens is sized by its weight 0...3; give weight, not size");
    const angle = given.angle === undefined ? 0 : within(given.angle, -2 * Math.PI, 2 * Math.PI, where, "a lens's angle", " radians");
    const weight = given.weight === undefined ? 1 : wholeWithin(given.weight, 0, 3, where, "a lens's weight");
    // Rounded half away from zero, as Swift's rounded() is, so the bake and the engine's lensSize agree.
    const turns = (angle % Math.PI) / (Math.PI / 16);
    const k = Math.sign(turns) * Math.round(Math.abs(turns));
    return ((k % 16) + 16) % 16 | weight << 4;
  }

  // A cell's 48 bits as the engine reads them, GlyphCell in CozyCore's GlyphTheme.swift, which this packing must match:
  // from the lowest bit, column 7, row 9, the shade flag 1; then a put's mark 5, size 6, ink 12, through 3, ground 3,
  // tile 1, emits 1 (bit 47), or a shade's factor 8, or a light's lays 1 (bit 17), feeds 1 (18), feeds the wide reach
  // 1 (19), the light flag (25), ink 12 and strength 8; the rest clear. Kept as one number, lo + hi × 2^32, since a
  // JavaScript number holds 48 bits exactly and a frame keeps one a place.
  function packPut(column, row, mark, size, ink, through, ground, tile, emits) {
    const lo = (column | row << 7 | mark << 17 | size << 22 | (ink & 0xf) << 28) >>> 0;
    const hi = (ink >> 4 & 0xff) | through << 8 | ground << 11 | (tile ? 1 << 14 : 0) | (emits ? 1 << 15 : 0);
    return hi * TWO_32 + lo;
  }
  function packShade(column, row, factor) {
    return (column | row << 7 | 1 << 16 | factor << 17) >>> 0;
  }
  function packLight(column, row, ink, strength, lays, feeds) {
    const fed = feeds === null ? 0 : 1 << 18 | (feeds === "wide" ? 1 << 19 : 0);
    const lo = (column | row << 7 | 1 << 16 | (lays ? 1 << 17 : 0) | fed | 1 << 25 | (ink & 0x3f) << 26) >>> 0;
    const hi = (ink >> 6 & 0x3f) | strength << 6;
    return hi * TWO_32 + lo;
  }
  const isShadeCell = (cell) => (cell % TWO_32) >>> 16 & 1;

  // One layer's cells, six bytes a cell, lowest first, in a buffer that grows as frames are drawn: a frame's cells are
  // packed as soon as its draw has returned, so a bake never holds a cell as an object past its frame.
  function cellBytes() {
    let bytes = new Uint8Array(6 * 1024), length = 0;
    return {
      push(cell) {
        if (length + 6 > bytes.length) {
          const grown = new Uint8Array(bytes.length * 2);
          grown.set(bytes);
          bytes = grown;
        }
        const lo = cell % TWO_32, hi = (cell - lo) / TWO_32;
        bytes[length] = lo & 0xff;
        bytes[length + 1] = lo >>> 8 & 0xff;
        bytes[length + 2] = lo >>> 16 & 0xff;
        bytes[length + 3] = lo >>> 24 & 0xff;
        bytes[length + 4] = hi & 0xff;
        bytes[length + 5] = hi >>> 8 & 0xff;
        length += 6;
      },
      buffer: () => bytes.slice(0, length).buffer,
    };
  }

  // A free layer's marks, lowest first, in a buffer that grows as frames are drawn: the low word then the high one,
  // eight bytes a mark in a strip, and in a screen a third word of its place's high bits, twelve (R11), as GlyphFreeMark
  // in CozyCore's GlyphFreeMark.swift packs them, which this packing must match.
  function freeBytes(screen) {
    const size = screen ? 12 : 8;
    let bytes = new Uint8Array(size * 1024), length = 0;
    return {
      push(lo, hi, third) {
        if (length + size > bytes.length) {
          const grown = new Uint8Array(bytes.length * 2);
          grown.set(bytes);
          bytes = grown;
        }
        for (let k = 0; k < 4; k++) bytes[length + k] = lo >>> (8 * k) & 0xff;
        for (let k = 0; k < 4; k++) bytes[length + 4 + k] = hi >>> (8 * k) & 0xff;
        if (screen) for (let k = 0; k < 4; k++) bytes[length + 8 + k] = third >>> (8 * k) & 0xff;
        length += size;
      },
      buffer: () => bytes.slice(0, length).buffer,
    };
  }

  // A cloud's points, twelve bytes a point, lowest first: three words as GlyphCloudPoint in CozyCore packs them, which
  // this packing must match.
  function cloudBytes() {
    let bytes = new Uint8Array(12 * 1024), length = 0;
    return {
      push(w0, w1, w2) {
        if (length + 12 > bytes.length) {
          const grown = new Uint8Array(bytes.length * 2);
          grown.set(bytes);
          bytes = grown;
        }
        for (let k = 0; k < 4; k++) bytes[length + k] = w0 >>> (8 * k) & 0xff;
        for (let k = 0; k < 4; k++) bytes[length + 4 + k] = w1 >>> (8 * k) & 0xff;
        for (let k = 0; k < 4; k++) bytes[length + 8 + k] = w2 >>> (8 * k) & 0xff;
        length += 12;
      },
      bytes: () => bytes.slice(0, length),
    };
  }

  // The octahedral code (7 + 7 bits) of a direction, GlyphCloudPoint.code(of:) step for step. The direction has a
  // finite, positive sum of its parts' sizes; the caller has seen to that.
  function cloudCode(x, y, z) {
    const sum = Math.abs(x) + Math.abs(y) + Math.abs(z);
    let u = x / sum, v = y / sum;
    if (z < 0) {
      const folded = [(1 - Math.abs(v)) * (u < 0 ? -1 : 1), (1 - Math.abs(u)) * (v < 0 ? -1 : 1)];
      u = folded[0];
      v = folded[1];
    }
    const step = (value) => Math.min(127, Math.max(0, Math.round((value * 0.5 + 0.5) * 127)));
    return step(u) | step(v) << 7;
  }

  // How much nearer another character must be before `nearest` lets go of the one it keeps, as a distance over the
  // six numbers, when the theme does not say.
  const GLYPH_KEEP_BY = 0.12;

  // What a theme knows of its characters from what the bake gave: `api`, which the theme reads as g.chars ({set,
  // count, index(ch) or -1, shape(ch) its six numbers, cover(ch), nearest, shade, wheel}), `index(ch, where)`, a
  // character's place or a refusal that names the set, `wheel`, each character's place on the wheel by its index, and
  // `byWheel`, the character's index at each place of the wheel.
  function charsOf(given) {
    const set = given.set, chars = Array.from(set), places = new Map(chars.map((ch, i) => [ch, i]));
    const shapes = given.shapes.map((shape) => Object.freeze(shape.slice())), covers = given.covers.slice();
    const index = (ch, where) => {
      const i = typeof ch === "string" ? places.get(ch) : undefined;
      if (i === undefined) fail(where, show(ch) + " is not one of the theme's characters, which are " + show(set));
      return i;
    };
    // The set by cover, rising, equal covers in the set's order; and each character's place on it.
    const byCover = chars.map((_, i) => i).sort((a, b) => covers[a] - covers[b] || a - b);
    const wheel = new Array(chars.length);
    byCover.forEach((i, k) => { wheel[i] = k; });
    // The squared distance from a character's shape to the samples.
    const away = (i, samples) => {
      let sum = 0;
      for (let b = 0; b < 6; b++) sum += (shapes[i][b] - samples[b]) ** 2;
      return sum;
    };
    // The character whose shape is nearest six numbers 0...1 (R6's boxes, R7's rule): by squared distance over all of
    // `among` (every character without it), the lowest index winning a tie; with `keep`, that one unless the nearest
    // lies nearer than it by more than `by` (0.12 without it), both as distances.
    function nearest(samples, options, where) {
      list(samples, 6, 6, where, "the samples");
      samples.forEach((v, b) => within(v, 0, 1, where, "sample " + b));
      const given = options === undefined ? {} : fields(options, ["among", "keep", "by"], where, "the options");
      let among = null;
      if (given.among !== undefined) {
        if (typeof given.among !== "string") throw new TypeError(where + ": among is a string of the theme's characters, not " + show(given.among));
        among = Array.from(given.among).map((ch) => index(ch, where + ", among")).sort((a, b) => a - b);
        if (among.length === 0) fail(where, "among has no character; give at least one, or no among for all");
      }
      const keep = given.keep === undefined ? -1 : index(given.keep, where + ", keep");
      const by = given.by === undefined ? GLYPH_KEEP_BY : number(given.by, where, "by");
      if (by < 0) fail(where, "by is 0 or more, not " + by);
      let best = -1, bestAway = Infinity;
      for (const i of among === null ? chars.keys() : among) {
        const d = away(i, samples);
        if (d < bestAway) { best = i; bestAway = d; }
      }
      if (keep >= 0 && keep !== best && !(Math.sqrt(away(keep, samples)) - Math.sqrt(bestAway) > by)) best = keep;
      return chars[best];
    }
    const api = Object.freeze({
      set, count: chars.length,
      index: (ch) => (typeof ch === "string" && places.has(ch) ? places.get(ch) : -1),
      shape: (ch) => shapes[index(ch, "g.chars.shape")],
      cover: (ch) => covers[index(ch, "g.chars.cover")],
      // The character whose shape is nearest `samples`, six numbers 0...1 for a cell's light in its six boxes, with
      // {among, keep, by}: see nearest above.
      nearest: (samples, options) => nearest(samples, options, "g.chars.nearest"),
      // The character nearest an even light `level` 0...1 in all six boxes, with nearest's options.
      shade: (level, options) => {
        const at = "g.chars.shade";
        const v = within(level, 0, 1, at, "the level");
        return nearest([v, v, v, v, v, v], options, at);
      },
      // The set's characters by cover, rising, equal covers in the set's order.
      wheel: byCover.map((i) => chars[i]).join(""),
    });
    return {api, index, wheel, byWheel: byCover};
  }

  // A theme's forms: `canvas` is the strip's canvas, `screen` the screen's, and a theme gives one or both. A run builds
  // one form, and g is that form's; the head lists every form the source declared as `forms`, which only a run's head
  // carries, so the bake knows what else to run.
  function glyphs(options) {
    const where = "cozy.glyphs";
    fields(options, ["name", "title", "author", "version", "license", "canvas", "screen", "chars"], where, "a glyph theme");
    if (options.canvas !== undefined) {
      fields(options.canvas, ["columns", "rows", "anchor", "cell", "densities", "ground", "tone"], where, "the canvas");
    }
    if (options.screen !== undefined) {
      fields(options.screen, ["columns", "rows", "focus", "cell", "densities", "ground", "tone"], where, "the screen");
    }
    const declared = GLYPH_FORMS.filter((f) => options[f === "strip" ? "canvas" : "screen"] !== undefined);
    if (declared.length === 0) {
      fail(where, "a glyph theme gives its strip's canvas (canvas), its screen's (screen) or both");
    }
    const form = GLYPH_FORM === null ? declared[0] : GLYPH_FORM;
    if (!declared.includes(form)) throw new Error(GLYPH_NO_FORM + JSON.stringify({asked: form, has: declared}));
    // The form's canvas, and what this run's messages call it. A screen canvas takes its cell and ground from the
    // strip's canvas when it gives none of its own, since the forms must agree on both anyway; never its tone, which
    // each form gives for itself.
    const onScreen = form === "screen";
    const given = onScreen ? options.screen : options.canvas;
    const named = onScreen ? "the screen" : "the canvas";
    const shared = (key) => given[key] !== undefined || !onScreen || options.canvas === undefined
      ? given[key] : options.canvas[key];
    const head = {
      format: 2,
      name: glyphName(options.name, where, "the name"),
      title: text(options.title, where, "title"),
      author: text(options.author, where, "author"),
      version: text(options.version, where, "version"),
      license: text(options.license, where, "license"),
      canvas: onScreen
        ? {
          columns: wholeWithin(given.columns, 1, GLYPH_SCREEN_COLUMNS, where, "the screen's columns"),
          rows: wholeWithin(given.rows, 1, GLYPH_ROWS, where, "the screen's rows"),
          form: "screen",
          focus: list(given.focus, 2, 2, where, "the screen's focus [x, y]")
            .map((n, k) => within(n, 0, 1, where, "the screen's focus " + (k === 0 ? "x" : "y"))),
        }
        : {
          columns: wholeWithin(given.columns, 1, GLYPH_COLUMNS, where, "the canvas's columns"),
          rows: wholeWithin(given.rows, 1, GLYPH_ROWS, where, "the canvas's rows"),
          anchor: oneOf(given.anchor, GLYPH_ANCHORS, where, "the canvas's anchor"),
        },
      forms: declared,
    };
    // How the cells' grounds meet: soft flows from cell to cell, hard keeps each its own; soft is written as nothing.
    const groundGiven = shared("ground");
    if (groundGiven !== undefined) {
      if (oneOf(groundGiven, GLYPH_GROUNDS, where, named + "'s ground") === "hard") head.canvas.ground = "hard";
    }
    // Density 1's canvas, in its cells; the cell in the theme's points.
    const columns = head.canvas.columns, rowCount = head.canvas.rows;
    // What the caps that count cells are multiplied by: a screen canvas's area factor, a strip canvas's 1.
    const area = onScreen ? Math.min(Math.max(1, columns * rowCount / GLYPH_AREA_CELLS), GLYPH_LARGEST_AREA) : 1;
    let cellWidth = 3, cellHeight = 3;
    const cellGiven = shared("cell");
    if (cellGiven !== undefined) {
      list(cellGiven, 2, 2, where, named + "'s cell [width, height]");
      cellWidth = wholeWithin(cellGiven[0], GLYPH_CELL_SIDE[0], GLYPH_CELL_SIDE[1], where, "the cell's width in points");
      cellHeight = wholeWithin(cellGiven[1], GLYPH_CELL_SIDE[0], GLYPH_CELL_SIDE[1], where, "the cell's height in points");
      if (cellWidth !== 3 || cellHeight !== 3) head.canvas.cell = [cellWidth, cellHeight];
    }
    // The canvas's tone (R2, R12): 1, 2 or 4 tone cells a side of its cell, dividing both sides into whole points; a
    // theme draws in tone (g.surface and the tone layers) only with one. None when not given.
    let tone = null;
    if (given.tone !== undefined) {
      tone = given.tone;
      if (!GLYPH_TONES.includes(tone)) {
        fail(where, "the canvas's tone is 1, 2 or 4 tone cells a side of its cell, not " + show(tone));
      }
      if (cellWidth % tone !== 0 || cellHeight % tone !== 0) {
        fail(where, "the canvas's tone " + tone + " does not divide its cell of " + cellWidth + " × " + cellHeight
          + " pt into tone cells of whole points");
      }
      head.canvas.tone = tone;
    }
    // The theme's characters (R5): asked for at once while the bake has not given them for this ask and this cell,
    // then known by what it gave, the same in every density's run.
    let chars;
    if (options.chars !== undefined) {
      const asked = options.chars === true ? null : charSet(options.chars, where);
      const given = globalThis.COZY_GLYPH_CHARS;
      if (!isObject(given) || given.asked !== asked || !Array.isArray(given.cell)
        || given.cell[0] !== cellWidth || given.cell[1] !== cellHeight) {
        throw new Error(GLYPH_WANTS + JSON.stringify({set: asked, cell: [cellWidth, cellHeight]}));
      }
      chars = charsOf(given);
      head.chars = given.set;
    }
    let densities = [1];
    if (given.densities !== undefined) {
      const listed = given.densities;
      if (!Array.isArray(listed)) throw new TypeError(where + ": " + named + "'s densities is a list, not " + show(listed));
      if (listed.length === 0) fail(where, named + "'s densities is empty; the first density is 1");
      if (listed.length > GLYPH_DENSITIES) {
        fail(where, named + " has " + listed.length + " densities, over the " + GLYPH_DENSITIES + " a theme may have");
      }
      listed.forEach((d, i) => {
        const what = named + "'s densities[" + i + "]";
        number(d, where, what);
        if (i === 0) {
          if (d !== 1) fail(where, named + "'s densities begin at " + d + "; the first density is 1");
          return;
        }
        if (!(d > listed[i - 1])) fail(where, what + " " + d + " does not rise from " + listed[i - 1]);
        if (d > GLYPH_DENSEST) fail(where, what + " " + d + " is over the densest, " + GLYPH_DENSEST);
        const c = columns * d, r = rowCount * d;
        if (Math.abs(c - Math.round(c)) > 1e-6 || Math.abs(r - Math.round(r)) > 1e-6) {
          fail(where, what + " " + d + " gives " + c + " columns and " + r + " rows, not a whole number of each");
        }
      });
      densities = listed.slice();
      if (densities.length > 1) head.canvas.densities = densities;
    }
    // The density this run builds, the densest not over the scale wanted (the first when none is), and its canvas.
    const density = densities.filter((d) => d <= GLYPH_WANTED + 1e-9).reduce((a, b) => Math.max(a, b), densities[0]);
    if (density !== 1) head.density = density;
    const denseColumns = Math.round(columns * density), denseRows = Math.round(rowCount * density);
    const across = Math.ceil(denseColumns / GLYPH_TILE_COLUMNS), tileCount = across * Math.ceil(denseRows / GLYPH_TILE_ROWS);
    const frameCells = Math.floor(GLYPH_FRAME_CELLS * density * density * area);
    // A grid particles field's count, in density 1's terms whatever the density built (GlyphCaps.particles(at: 1)),
    // and a free one's (GlyphCaps.grains(area:)).
    const particleCap = Math.floor(GLYPH_PARTICLES * area), grainCap = Math.floor(GLYPH_GRAINS * area);
    // What the theme's clouds may cover in square points (GlyphCaps.cloudArea(area:)).
    const cloudCap = Math.floor(GLYPH_CLOUD_AREA * area);
    // The canvas in the theme's points, the same in every density; a density's cell in them.
    const width = columns * cellWidth, height = rowCount * cellHeight;
    const denseCell = Object.freeze({width: cellWidth / density, height: cellHeight / density});
    // Where a cell of the density lies and which cell a point lies in, in the theme's points from the canvas's
    // top-left: a cell's centre, and the cell a point lies in (which may lie outside the canvas).
    const grid = Object.freeze({
      density, columns: denseColumns, rows: denseRows, cell: denseCell,
      x: (column) => (number(column, "g.x", "a column") + 0.5) * denseCell.width,
      y: (row) => (number(row, "g.y", "a row") + 0.5) * denseCell.height,
      column: (x) => Math.floor(number(x, "g.column", "x") / denseCell.width),
      row: (y) => Math.floor(number(y, "g.row", "y") / denseCell.height),
    });
    // The tone grid in the density built, with a tone: its columns and rows and its tone cell {width, height} in the
    // theme's points. A tone layer counts its places on it in its own steps.
    const toneGrid = tone === null ? null : Object.freeze({
      columns: denseColumns * tone, rows: denseRows * tone,
      cell: Object.freeze({width: denseCell.width / tone, height: denseCell.height / tone}),
    });
    let rim = null, stops = null, glow = null;
    // Each ink's colours, one a stop, and the ink's number by its colours, so equal inks are one.
    const inks = [], inkNumbers = new Map();
    // The stack in the order it was declared: {head, bytes} for a layer, {head} for a field.
    const stack = [], names = new Set();
    // Each entry's rows, given by cozy.rows(): kept per theme, so the rows are those of the theme built last.
    const thingRows = {things: dict(), plateShapes: dict()};
    rows = thingRows;
    // The layer whose draw is running, if one is: a draw makes no other layer.
    let drawing = null;
    // The cameras g.camera made, which a cloud takes. What each cloud holds and covers is kept on its entry, and the
    // theme's sums are counted in g.doc(), when its either groups are known.
    const cameras = new Set();
    // Each cloud's entry by the handle g.cloud gave, so that a cloud may ride another by its handle.
    const cloudEntries = new Map();
    // The theme's materials as the file holds them ({among, gain, dim, ground}), each handle g.material gave by its
    // index, and each handle by its numbers, so that two calls that say the same give the same handle.
    const materials = [], materialIndex = new Map(), materialByNumbers = new Map();
    // The theme's surfaces as the file holds them, each handle g.surface gave by its index, and each handle by its
    // numbers, as the materials are; and the bytes the plates of its tone stills and parts take so far.
    const surfaces = [], surfaceIndex = new Map(), surfaceByNumbers = new Map();
    let tonePlates = 0;
    // The theme's own events, {name, every}, as g.event gives them, and the share of the sky it sees (g.sky; 1 when not
    // given).
    const events = [];
    let sky = null;

    function fresh(entryName, at) {
      glyphName(entryName, at, "the name");
      if (drawing !== null) fail(at, "called inside " + drawing + "'s draw; make layers one after another");
      if (names.has(entryName)) fail(at, "there is already a layer or field " + show(entryName));
    }

    function hexOf(rgb) {
      return "#" + rgb.map((c) => Math.min(255, Math.max(0, Math.round(c))).toString(16).padStart(2, "0")).join("");
    }
    const channels = (hex) => [1, 3, 5].map((k) => parseInt(hex.slice(k, k + 2), 16));

    function inkOf(colours, at) {
      if (stops === null) fail(at, "give the stops with g.stops before any ink");
      const list = typeof colours === "string" ? stops.map(() => colours) : colours;
      if (!Array.isArray(list) || list.length !== stops.length) {
        fail(at, "an ink is one colour \"#rrggbb\" for every stop, or a list of " + stops.length + ", one a stop");
      }
      const made = list.map((c, k) => color(c, at + " colour " + (k + 1)).toLowerCase());
      const key = made.join(",");
      let number = inkNumbers.get(key);
      if (number === undefined) {
        // Past 4 096 inks the head holds more colours than the reader takes, so the bake refuses the theme.
        number = inks.length;
        inks.push(made);
        inkNumbers.set(key, number);
      }
      return number;
    }

    // Whether `word` is a number written in decimal: a sign or none, digits with a point among them or not, and an
    // exponent or none.
    function decimal(word) {
      let k = 0, digits = 0;
      const digit = (ch) => ch >= "0" && ch <= "9";
      if (word[k] === "+" || word[k] === "-") k++;
      while (digit(word[k])) { k++; digits++; }
      if (word[k] === ".") { k++; while (digit(word[k])) { k++; digits++; } }
      if (digits === 0) return false;
      if (word[k] === "e" || word[k] === "E") {
        k++;
        if (word[k] === "+" || word[k] === "-") k++;
        if (!digit(word[k])) return false;
        while (digit(word[k])) k++;
      }
      return k === word.length;
    }

    // The numbers the engine knows, as a refusal ends: the window's and the world's on lines of their own, so that
    // neither is cut where a said line ends.
    function knownNumbers() {
      const windows = GLYPH_NUMBERS.filter((n) => !GLYPH_WORLDS_NUMBERS.includes(n));
      return "; it knows the window's " + windows.join(", ") + "\nand the world's " + GLYPH_WORLDS_NUMBERS.join(", ");
    }

    // A when's atoms, passed on as given; an `in:<number>:<from>:<to>` among them, "!" before it or not, names a number
    // the engine knows and a span of finite numbers that does not run backwards (GlyphAtom.parse, F20). The reader
    // holds the rest.
    function atoms(given, at) {
      const flat = given.length === 1 && Array.isArray(given[0]) ? given[0] : given;
      if (flat.length === 0) fail(at, "when names at least one atom");
      return flat.map((atom) => {
        name(atom, at, "an atom");
        const body = atom.startsWith("!") ? atom.slice(1) : atom;
        if (body.startsWith("in:")) {
          const parts = body.slice(3).split(":");
          const fits = parts.length === 3 && GLYPH_NUMBERS.includes(parts[0]) && decimal(parts[1]) && decimal(parts[2])
            && Number.isFinite(Number(parts[1])) && Number.isFinite(Number(parts[2])) && Number(parts[1]) <= Number(parts[2]);
          if (!fits) {
            fail(at, "the engine does not know " + show(atom) + "; in:<number>:<from>:<to> names a number the engine knows "
              + "and a span whose from is not over its to" + knownNumbers());
          }
        }
        return atom;
      });
    }

    // A follow's source, line and inertia (R24), as the head holds them: `of` a number's name, {pulse, seconds} (an
    // event's pulse, 1 at the event and falling to 0 over `seconds` 0.1...600) or {when: [atoms]} (1 while they hold,
    // else 0); `line` 2 to 8 points [at, value] whose at rises, the value held flat outside them and linear between; and
    // `inertia` 0...600 s (0, written as nothing), the time the value takes to near what the line gives. A pulse's event
    // and the values the line may take are held in g.doc(), when the theme's events and the layer are known.
    function followMade(given, at) {
      const made = {};
      const of = given.of;
      if (typeof of === "string") {
        if (!GLYPH_NUMBERS.includes(of)) {
          fail(at, "of " + show(of) + " is no number the engine knows" + knownNumbers());
        }
        made.of = of;
      } else if (isObject(of) && of.pulse !== undefined) {
        fields(of, ["pulse", "seconds"], at, "a pulse");
        made.of = {
          pulse: name(of.pulse, at, "a pulse's event"),
          seconds: within(of.seconds, GLYPH_PULSE_SECONDS[0], GLYPH_PULSE_SECONDS[1], at, "a pulse's seconds"),
        };
      } else if (isObject(of) && of.when !== undefined) {
        fields(of, ["when"], at, "a when");
        if (!Array.isArray(of.when)) throw new TypeError(at + ": when is a list of atoms, not " + show(of.when));
        made.of = {when: atoms([of.when], at + " when")};
      } else {
        fail(at, "of is neither a number's name, a pulse {pulse, seconds} nor a when {when}, not " + show(of));
      }
      if (!Array.isArray(given.line)) throw new TypeError(at + ": line is a list of [at, value], not " + show(given.line));
      const count = given.line.length;
      if (count < GLYPH_FOLLOW_POINTS[0] || count > GLYPH_FOLLOW_POINTS[1]) {
        fail(at, "a line of " + count + " point" + (count === 1 ? "" : "s") + ", it must be " + GLYPH_FOLLOW_POINTS[0]
          + " to " + GLYPH_FOLLOW_POINTS[1]);
      }
      made.line = given.line.map((pair, k) => {
        if (!Array.isArray(pair) || pair.length !== 2 || typeof pair[0] !== "number" || !Number.isFinite(pair[0])
          || typeof pair[1] !== "number" || !Number.isFinite(pair[1])) {
          fail(at, "line[" + k + "] is not a pair of finite numbers [at, value], but " + show(pair));
        }
        return [pair[0], pair[1]];
      });
      made.line.forEach((point, k) => {
        if (k > 0 && !(point[0] > made.line[k - 1][0])) fail(at, "the line's point " + k + " does not rise in at");
      });
      if (given.inertia !== undefined) {
        const inertia = within(given.inertia, GLYPH_FOLLOW_INERTIA[0], GLYPH_FOLLOW_INERTIA[1], at, "inertia", " s");
        if (inertia !== 0) made.inertia = inertia;
      }
      return made;
    }

    // Whether `word` is an event: one the engine gives or one of the theme's own.
    const isEvent = (word) => GLYPH_EVENTS.includes(word) || events.some((event) => event.name === word);

    // What a put may give: a lens takes angle and weight instead of size, a character (mark "char") its `char`
    // instead of all three, and any put may be a tile and may emit.
    const PUT_KEYS = ["mark", "char", "size", "angle", "weight", "ink", "through", "ground", "tile", "emit"];

    // The mark and its size from what a put, a tone's step or a grid particles field gives (R11): one of GLYPH_MARKS
    // sized as glyphSize sizes it, or "char" with `char`, one of the theme's characters, whose place in the set is its
    // size; a character has no size, angle or weight.
    function markAndSize(given, at) {
      if (given.mark === "char") {
        if (chars === undefined) {
          fail(at, "a character is one of the theme's; give the theme's characters as chars in cozy.glyphs");
        }
        for (const key of ["size", "angle", "weight"]) {
          if (given[key] !== undefined) fail(at, "a character has no size, angle or weight; give no " + key);
        }
        return {mark: GLYPH_CHAR, size: chars.index(given.char, at)};
      }
      if (typeof given.mark !== "string" || GLYPH_MARKS[given.mark] === undefined) {
        fail(at, show(given.mark) + " is not a mark: " + Object.keys(GLYPH_MARKS).concat("char").join(", "));
      }
      if (given.char !== undefined) fail(at, "char goes with mark \"char\", not with a " + given.mark);
      const mark = GLYPH_MARKS[given.mark];
      return {mark, size: glyphSize(given, mark, at)};
    }

    // What a light may give.
    const LIGHT_KEYS = ["ink", "strength", "lay", "glow"];

    // The tile a place of the density's canvas lies in (GlyphTiles), row-major.
    const tileOf = (place) => {
      const row = Math.floor(place / denseColumns), column = place - row * denseColumns;
      return Math.floor(column / GLYPH_TILE_COLUMNS) + across * Math.floor(row / GLYPH_TILE_ROWS);
    };

    // A frame's api: the last write to a place wins, a put, a shade or a light, and a frame keeps one cell a place,
    // since the engine draws a still from a plate that holds one cell a place. `feeding` gathers what the layer's
    // frames give the glow: the reaches its lights feed and whether a put emits. Columns and rows are the density's,
    // and the frame says its density, its canvas and where its cells lie in points as g does.
    function frameOf(owner, feeding) {
      const placed = new Map();
      let open = true;
      const api = {
        density, columns: denseColumns, rows: denseRows, cell: denseCell,
        x: grid.x, y: grid.y, column: grid.column, row: grid.row,
        put(column, row, cell) {
          const at = owner + ", put";
          if (!open) fail(at, "a frame's f works only while its draw runs");
          whole(column, at, "a column");
          whole(row, at, "a row");
          if (!isObject(cell)) throw new TypeError(at + ": a put is {mark, size, ink, through, ground}, not " + show(cell));
          for (const key in cell) {
            if (!PUT_KEYS.includes(key)) fail(at, "unknown key " + show(key) + "; a put has " + PUT_KEYS.join(", "));
          }
          const {mark, size} = markAndSize(cell, at);
          const ink = whole(cell.ink, at, "an ink");
          if (ink < 0 || ink >= inks.length) fail(at, "ink " + ink + " is not one of the theme's; make it with g.ink");
          const through = cell.through === undefined ? 0 : steps(cell.through, 7, at, "through");
          const ground = cell.ground === undefined ? 0 : steps(cell.ground, 7, at, "ground");
          const tile = cell.tile === undefined ? false : flag(cell.tile, at, "tile");
          const emits = cell.emit === undefined ? false : flag(cell.emit, at, "emit");
          if (column < 0 || column >= denseColumns || row < 0 || row >= denseRows) return;
          if (emits) feeding.emits = true;
          placed.set(row * denseColumns + column,
            packPut(column % GLYPH_TILE_COLUMNS, row % GLYPH_TILE_ROWS, mark, size, ink, through, ground, tile, emits));
        },
        shade(column, row, factor) {
          const at = owner + ", shade";
          if (!open) fail(at, "a frame's f works only while its draw runs");
          whole(column, at, "a column");
          whole(row, at, "a row");
          const steps255 = steps(factor, 255, at, "a factor");
          if (column < 0 || column >= denseColumns || row < 0 || row >= denseRows) return;
          placed.set(row * denseColumns + column, packShade(column % GLYPH_TILE_COLUMNS, row % GLYPH_TILE_ROWS, steps255));
        },
        // A light: its ink times its strength 0...1 added to the ink and ground under it, the mark left as it lies;
        // `lay` (true when not given) lays it on its own cell, `glow` ("near" or "wide") feeds that reach of the
        // theme's glow. A light lays or feeds.
        light(column, row, cell) {
          const at = owner + ", light";
          if (!open) fail(at, "a frame's f works only while its draw runs");
          whole(column, at, "a column");
          whole(row, at, "a row");
          if (!isObject(cell)) throw new TypeError(at + ": a light is {ink, strength, lay}, not " + show(cell));
          for (const key in cell) {
            if (!LIGHT_KEYS.includes(key)) fail(at, "unknown key " + show(key) + "; a light has " + LIGHT_KEYS.join(", "));
          }
          const ink = whole(cell.ink, at, "an ink");
          if (ink < 0 || ink >= inks.length) fail(at, "ink " + ink + " is not one of the theme's; make it with g.ink");
          const strength = steps(cell.strength, 255, at, "a strength");
          const lays = cell.lay === undefined ? true : flag(cell.lay, at, "lay");
          const feeds = cell.glow === undefined ? null : oneOf(cell.glow, GLYPH_REACHES, at, "a reach of the glow");
          if (!lays && feeds === null) fail(at, "a light that neither lays nor feeds a glow does nothing");
          if (column < 0 || column >= denseColumns || row < 0 || row >= denseRows) return;
          if (feeds !== null) feeding.reaches.add(feeds);
          placed.set(row * denseColumns + column,
            packLight(column % GLYPH_TILE_COLUMNS, row % GLYPH_TILE_ROWS, ink, strength, lays, feeds));
        },
      };
      // A layer of cells has no tone cells; f.tone says where they go.
      api.tone = () => fail(owner + ", tone", "a layer of cells lays put, shade and light; f.tone belongs to a tone "
        + "layer, made with g.toneStill, g.toneLoop, g.toneClip or g.toneParts");
      return {
        api: Object.freeze(api),
        // Packs the frame's cells, shades and lights before puts, each run tile by tile, and gives [shades, puts],
        // or in a density of several tiles each tile's two: [shades₀, puts₀, shades₁, puts₁, …].
        close(bytes) {
          open = false;
          if (tileCount === 1) {
            let shades = 0;
            for (const cell of placed.values()) if (isShadeCell(cell)) { bytes.push(cell); shades++; }
            for (const cell of placed.values()) if (!isShadeCell(cell)) bytes.push(cell);
            return [shades, placed.size - shades];
          }
          const runs = [];
          for (let t = 0; t < tileCount; t++) runs.push({shades: [], puts: []});
          for (const [place, cell] of placed) (isShadeCell(cell) ? runs[tileOf(place)].shades : runs[tileOf(place)].puts).push(cell);
          for (const run of runs) for (const cell of run.shades) bytes.push(cell);
          for (const run of runs) for (const cell of run.puts) bytes.push(cell);
          return runs.flatMap((run) => [run.shades.length, run.puts.length]);
        },
        size: () => placed.size,
        // For the library, never the theme: the cells the draw placed, by place (row × columns + column), and a
        // packed cell laid at a place as a put would lay it.
        cells: () => placed,
        place(place, cell) {
          if (!isShadeCell(cell) && Math.floor(cell / TWO_32) >> 15 & 1) feeding.emits = true;
          placed.set(place, cell);
        },
      };
    }

    // A layer of `count` frames each held `every` ticks; draw(f, k, frame) draws frame k when `wanted` takes it, `frame`
    // the library's own hold on it (frameOf).
    function layer(layerName, kind, every, count, draw, at, chain, wanted) {
      if (typeof draw !== "function") throw new TypeError(at + ": draw is a function, not " + show(draw));
      const bytes = cellBytes(), frames = [];
      const owner = kind + " " + show(layerName);
      const feeding = {reaches: new Set(), emits: false};
      drawing = owner;
      try {
        const empty = new Array(2 * tileCount).fill(0);
        // A loop's and a clip's frame is held to the cells a frame may draw in the density; a still and parts are not.
        const capped = kind === "loop" || kind === "clip";
        for (let k = 0; k < count; k++) {
          if (!wanted(k)) { frames.push(empty.slice()); continue; }
          const frame = frameOf(owner + " frame " + k, feeding);
          try {
            draw(frame.api, k, frame);
          } finally {
            frames.push(frame.close(bytes));
          }
          if (capped && frame.size() > frameCells) {
            fail(at + " frame " + k, "draws " + frame.size() + " cells, over the " + frameCells + " a frame may draw"
              + (density === 1 ? "" : " in density " + density));
          }
        }
      } finally {
        drawing = null;
      }
      const entry = {head: {layer: layerName, kind, every, frames}, bytes: bytes.buffer(), owner, feeding};
      return layerHandle(entry, layerName, owner, chain, true);
    }

    // A layer's entry onto the stack, and its handle: when it shows, the clips it enters and exits by, the event it
    // plays on, how its emitting puts feed the glow, the either group it belongs to, and when `countable` the count that
    // shows its first parts.
    function layerHandle(entry, layerName, owner, chain, countable, cloud, toned) {
      stack.push(entry);
      names.add(layerName);
      thingRows.things["layer:" + layerName] = chain;
      const set = (key, value, word) => {
        if (entry.head[key] !== undefined) fail(owner + "." + word, "is given once");
        entry.head[key] = value;
      };
      const handle = {
        when(...given) { set("when", atoms(given, owner + ".when"), "when"); return handle; },
        enter(clip) { set("enter", name(clip, owner + ".enter", "a clip's name"), "enter"); return handle; },
        exit(clip) { set("exit", name(clip, owner + ".exit", "a clip's name"), "exit"); return handle; },
        // The event a clip plays on (R23): one the engine gives (commit, tenth, welcome, typed, meteor, meteorBelow,
        // newDay) or one of the theme's own (g.event), held in g.doc(). With {finishes: true} a clip begins only while
        // its when holds and then plays to its end though the when stops holding.
        on(event, options) {
          const at = owner + ".on";
          set("on", name(event, at, "an event"), "on");
          if (options !== undefined) {
            fields(options, ["finishes"], at, "on's options");
            if (options.finishes !== undefined && flag(options.finishes, at, "finishes")) {
              if (entry.head.kind !== "clip") {
                fail(at, "finishes, and only a clip on an event is played to its end; this is a " + entry.head.kind);
              }
              entry.head.finishes = true;
            }
          }
          return handle;
        },
        count(counted) { set("count", name(counted, owner + ".count", "a count"), "count"); return handle; },
        // The either group the layer belongs to (R16): of a group's members only the first whose when holds shows, so
        // they show one at a time. The members stand next to each other in the stack, a member without when is the
        // group's last, and a clip is none, since it plays by its own event. The group takes one place of the stack, a
        // cap on what a frame draws counts its largest member, and the file's and memory's caps count every member.
        either(group) {
          const at = owner + ".either";
          glyphName(group, at, "an either group");
          if (entry.head.kind === "clip") {
            fail(at, "a clip is not a member of an either group; a clip plays by its own event");
          }
          set("either", group, "either");
          return handle;
        },
        // A value of the layer that follows a number, an event's pulse or a condition (R24), {what, of, line, inertia}
        // as followMade takes the last three, once a target. `what` and the line's values: `cover` a tone layer's
        // cells' coverage times 0...1 (not a lift's); `lift` a lift's tone times 0...1; `emit` the strength of a layer's
        // or cloud's feed to the glow times 0...4, a tone layer's for each emitting surface it lays, surface-wide, so
        // two tone layers that lay one emitting surface do not both follow emit (F4); `light` a cloud's points' light
        // times 0...4 and `points` the first share 0...1 of its points (a cloud of dots or in tone, F14); `gloss` its
        // surfaces' gloss times 0...4 and `front` its front's strength 0...1 (a cloud in tone, the latter with a front);
        // `count` the first so many parts (0...parts) and `pick` that one alone (0...parts − 1), not both and not beside
        // the layer's own count; `column` and `row` a tone layer of step 1 moved by so many of the theme's cells (within
        // ± its columns or rows), at most 15 such layers a theme; and a cloud's `turn` about the vertical axis and `tilt`
        // about the horizontal one through its pivot, with no inertia, and `lightElevation` its light's elevation over
        // the light's own bearing (a light not straight up or down), each in degrees, any finite value. A cloud whose
        // camera turns follows no turn unless it rides. g.doc() holds the target to the layer.
        follows(given) {
          const at = owner + ".follows";
          fields(given, ["what", "of", "line", "inertia"], at, "a follow");
          const what = oneOf(given.what, GLYPH_FOLLOW_TARGETS, at, "what a layer follows");
          if (GLYPH_ANGLE_TARGETS.includes(what)) {
            const made = entry.head.cloud;
            if (made === undefined) fail(at, "follows " + what + ", which only a cloud has; this is no cloud");
            if (what !== "lightElevation" && given.inertia !== undefined && given.inertia !== 0) {
              fail(at, "follows " + what + " with an inertia of " + show(given.inertia) + " s; a cloud's " + what + " has none");
            }
            if (what === "turn" && made.motion !== undefined && made.motion.kind === "turn" && made.rides === undefined) {
              fail(at, "follows turn, and its camera turns by its motion; a cloud turns by one or the other unless it rides");
            }
            if (what === "lightElevation") {
              const light = made.light;
              if (light === undefined) fail(at, "follows lightElevation, and the cloud has no light to raise");
              const length = Math.hypot(light[0], light[1], light[2]), across = Math.hypot(light[0], light[2]);
              if (!(across >= length / 1000)) {
                fail(at, "follows lightElevation, and its light [" + light.join(", ") + "] stands straight up or down; "
                  + "it has no bearing to raise it over");
              }
            }
          }
          const follows = entry.head.follows || [];
          if (follows.some((follow) => follow.what === what)) fail(at, "follows " + what + " twice");
          follows.push(Object.assign({what}, followMade(given, at)));
          entry.head.follows = follows;
          return handle;
        },
        // How the layer's emitting puts feed the glow: their ink times `strength` 0...4, to `reach`, "near" or "wide".
        emits(given) {
          const at = owner + ".emits";
          fields(given, ["strength", "reach"], at, "an emit");
          set("emit", {
            strength: within(given.strength, 0, GLYPH_EMIT, at, "the strength"),
            reach: oneOf(given.reach, GLYPH_REACHES, at, "a reach of the glow"),
          }, "emits");
          return handle;
        },
      };
      // A free layer has no parts, so nothing to count, and its marks feed no glow; a tone layer's surfaces feed the glow
      // in its place, and only its parts have a count.
      if (!countable) {
        delete handle.count;
        delete handle.emits;
      }
      if (toned) delete handle.emits;
      // A cloud has when, either, emits and follows and nothing else of a layer's, and says so to whoever asks for the
      // rest; a cloud in tone feeds the glow by its front's emit, not by shining points.
      if (cloud) {
        for (const word of ["enter", "exit", "on", "count"]) {
          handle[word] = () => fail(owner + "." + word, "a cloud has no " + word + "; it has only when, either, emits and "
            + "follows");
        }
        if (toned) {
          handle.emits = () => fail(owner + ".emits", "a cloud in tone feeds the glow by its front's emit; give front: "
            + "{points, lift, emit}");
        }
      }
      return Object.freeze(handle);
    }

    // What a free mark may give.
    const FREE_KEYS = ["mark", "size", "ink", "angle", "alpha", "add", "weight"];

    // A free layer of `count` frames each held `every` ticks: draw(f, k) lays frame k's marks when `wanted` takes it,
    // f.mark(x, y, {mark, size, ink, angle, alpha, add, weight}) with x and y in points from the canvas's top-left.
    function freeLayer(layerName, kind, every, count, draw, at, chain, wanted) {
      if (typeof draw !== "function") throw new TypeError(at + ": draw is a function, not " + show(draw));
      const bytes = freeBytes(onScreen), frames = [];
      const owner = "free " + kind + " " + show(layerName);
      drawing = owner;
      try {
        for (let k = 0; k < count; k++) {
          if (!wanted(k)) { frames.push([0, 0]); continue; }
          let n = 0, open = true;
          const api = Object.freeze({
            // A mark centred at (x, y): `size` in points over 0 to 32, `angle` in radians counter-clockwise on screen
            // (0 when not given), `alpha` 0...1 (1), `add` its ink added to what lies under it (false), `weight` 0...7
            // (3), a lens's thickness or a dot's softness from 4. A mark whose centre is outside the canvas is left out.
            mark(x, y, given) {
              const here = owner + " frame " + k + ", mark";
              if (!open) fail(here, "a frame's f works only while its draw runs");
              number(x, here, "x");
              number(y, here, "y");
              if (!isObject(given)) throw new TypeError(here + ": a mark is {" + FREE_KEYS.join(", ") + "}, not " + show(given));
              for (const key in given) {
                if (!FREE_KEYS.includes(key)) fail(here, "unknown key " + show(key) + "; a free mark has " + FREE_KEYS.join(", "));
              }
              if (!GLYPH_FREE_MARKS.includes(given.mark)) {
                fail(here, show(given.mark) + " is not a free mark: " + GLYPH_FREE_MARKS.join(", "));
              }
              const mark = GLYPH_MARKS[given.mark];
              const ink = inkIn(given.ink, here);
              const size = within(given.size, 0, GLYPH_FREE_POINTS, here, "a size", " pt");
              if (!(size > 0)) fail(here, "a size is over 0 pt, not " + size);
              const v = Math.max(1, Math.round(255 * Math.sqrt(size / GLYPH_FREE_POINTS)));
              // Within a turn before it is made a whole number, so no angle is too large for one.
              const angle = given.angle === undefined ? 0 : number(given.angle, here, "an angle");
              const turn = 2 * Math.PI, steps = Math.round((angle % turn) / turn * 256);
              const turned = ((steps % 256) + 256) % 256;
              const alpha = given.alpha === undefined ? 15 : Math.round(within(given.alpha, 0, 1, here, "alpha") * 15);
              const add = given.add === undefined ? false : flag(given.add, here, "add");
              const weight = given.weight === undefined ? 3 : wholeWithin(given.weight, 0, 7, here, "a weight");
              const fromRight = Math.round((width - x) * 4), down = Math.round(y * 4);
              if (fromRight < 0 || fromRight > width * 4 || down < 0 || down > height * 4) return;
              // A strip's free mark's place holds 2047 quarter points from the right edge and 8191 down; a screen's
              // 2²⁷ − 1 and 2¹⁶ − 1, past any screen canvas (GlyphFreeMark, R11).
              const most = onScreen ? [134217727, 65535] : [2047, 8191];
              if (fromRight > most[0] || down > most[1]) {
                fail(here, "lies " + (width - x) + " pt from the canvas's right edge and " + y + " pt down, past the "
                  + most[0] / 4 + " × " + most[1] / 4 + " pt a free mark's place holds");
              }
              const lo = ((fromRight & 0x7ff) | (down & 0x1fff) << 11 | v << 24) >>> 0;
              const hi = (mark | turned << 4 | ink << 12 | alpha << 24 | (add ? 1 << 28 : 0) | weight << 29) >>> 0;
              bytes.push(lo, hi, (fromRight >>> 11 | (down >>> 13) << 16) >>> 0);
              n++;
            },
          });
          try {
            draw(api, k);
          } finally {
            open = false;
            frames.push([0, n]);
          }
        }
      } finally {
        drawing = null;
      }
      const entry = {
        head: {layer: layerName, kind, every, frames, free: true}, bytes: bytes.buffer(), owner,
        feeding: {reaches: new Set(), emits: false},
      };
      return layerHandle(entry, layerName, owner, chain, false);
    }

    // A surface made of {ramp, dither, grain, threshold, takes, lit, gloss, emits} (R2): see g.surface. One already
    // made of the same numbers is given again.
    function surfaceMade(given, at) {
      if (tone === null) fail(at, "a surface is drawn in tone cells, and the canvas has no tone; give it one in cozy.glyphs");
      fields(given, ["ramp", "dither", "grain", "threshold", "takes", "lit", "gloss", "emits"], at, "a surface");
      const inksOf = (value, what) => {
        if (!Array.isArray(value)) throw new TypeError(at + ": " + what + " is a list of the theme's inks, not " + show(value));
        if (value.length < GLYPH_TONE_RAMP[0] || value.length > GLYPH_TONE_RAMP[1]) {
          fail(at, what + " is " + GLYPH_TONE_RAMP[0] + " to " + GLYPH_TONE_RAMP[1] + " of the theme's inks, not "
            + value.length);
        }
        return value.map((ink, k) => inkIn(ink, at + ", " + what + "[" + k + "]"));
      };
      const ramp = inksOf(given.ramp, "the ramp");
      const made = {ramp};
      // The defaults are left out, as the file leaves them out.
      const dither = given.dither === undefined ? 1 : within(given.dither, 0, 1, at, "dither");
      if (dither !== 1) made.dither = dither;
      const grain = given.grain === undefined ? 1 : oneOf(given.grain, GLYPH_TONE_GRAINS, at, "a grain in points");
      if (grain !== 1) made.grain = grain;
      const threshold = given.threshold === undefined ? "bayer" : oneOf(given.threshold, GLYPH_THRESHOLDS, at, "a threshold");
      if (threshold !== "bayer") made.threshold = threshold;
      const takes = given.takes === undefined ? 0 : within(given.takes, 0, GLYPH_TONE_TAKES, at, "takes");
      if (takes !== 0) made.takes = takes;
      if (given.lit !== undefined) {
        made.lit = inksOf(given.lit, "lit");
        if (made.lit.length !== ramp.length) {
          fail(at, "lit has " + made.lit.length + " inks and the ramp " + ramp.length + "; lit has as many as the ramp");
        }
      }
      if (given.gloss !== undefined) {
        const here = at + " gloss";
        fields(given.gloss, ["strength", "tightness"], here, "a gloss");
        made.gloss = {
          strength: within(given.gloss.strength, 0, GLYPH_GLOSS_STRENGTH, here, "the strength"),
          tightness: within(given.gloss.tightness, GLYPH_GLOSS_TIGHTNESS[0], GLYPH_GLOSS_TIGHTNESS[1], here, "the tightness"),
        };
      }
      if (given.emits !== undefined) {
        const here = at + " emits";
        fields(given.emits, ["strength", "reach"], here, "an emit");
        const strength = within(given.emits.strength, 0, GLYPH_EMIT, here, "the strength");
        // A strength of 0 would run the glow for nothing.
        if (!(strength > 0)) fail(here, "the strength is over 0 to " + GLYPH_EMIT + ", not " + strength);
        made.emits = {strength, reach: oneOf(given.emits.reach, GLYPH_REACHES, here, "a reach of the glow")};
      }
      const numbers = JSON.stringify([ramp, dither, grain, threshold, takes, made.lit || null, made.gloss || null,
        made.emits || null]);
      const known = surfaceByNumbers.get(numbers);
      if (known !== undefined) return known;
      if (surfaces.length >= GLYPH_SURFACES) {
        fail(at, "a theme has at most " + GLYPH_SURFACES + " surfaces, and this would be the " + (surfaces.length + 1) + "th");
      }
      const handle = Object.freeze({
        ramp: Object.freeze(ramp.slice()), dither, grain, threshold, takes,
        lit: made.lit === undefined ? undefined : Object.freeze(made.lit.slice()),
        gloss: made.gloss === undefined ? undefined : Object.freeze(Object.assign({}, made.gloss)),
        emits: made.emits === undefined ? undefined : Object.freeze(Object.assign({}, made.emits)),
      });
      surfaceIndex.set(handle, surfaces.length);
      surfaceByNumbers.set(numbers, handle);
      surfaces.push(made);
      return handle;
    }

    // A tone layer's {step, lift} (and a loop's or a clip's {seconds, every} beside them): `step` 1, 2 or 4 tone cells
    // a side of each of its cells (1 when not given), `lift` true for a layer whose cells add their tone to what lies
    // under them (false).
    function toneOptions(given, at, timing) {
      fields(given, timing ? ["seconds", "every", "step", "lift"] : ["step", "lift"], at, "a tone layer's options");
      const made = {
        step: given.step === undefined ? 1 : oneOf(given.step, GLYPH_TONE_STEPS, at, "a tone layer's step"),
        lift: given.lift === undefined ? false : flag(given.lift, at, "lift"),
      };
      if (timing) Object.assign(made, timed({seconds: given.seconds, every: given.every}, at));
      return made;
    }

    // A tone layer of `count` frames each held `every` ticks (R1): draw(f, k) lays frame k's tone cells when `wanted`
    // takes it with f.tone(column, row, {surface, tone, coverage}), on the tone grid in the layer's own steps.
    function toneLayer(layerName, kind, every, count, toned, draw, at, chain, wanted) {
      if (typeof draw !== "function") throw new TypeError(at + ": draw is a function, not " + show(draw));
      if (tone === null) {
        fail(at, "a tone layer is drawn in tone cells, and the canvas has no tone; give it one in cozy.glyphs");
      }
      const step = toned.step, lift = toned.lift;
      if (kind === "clip" && count * every > GLYPH_TONE_CLIP_TICKS) {
        fail(at, "a clip in tone of " + count * every + " ticks, over " + GLYPH_TONE_CLIP_TICKS / GLYPH_TICKS + " s");
      }
      // A still's and each part's frame is a plate of the whole canvas in tone, made for every view.
      if (kind === "still" || kind === "parts") {
        const capped = Math.floor(GLYPH_TONE_PLATE_BYTES * density * density * area);
        tonePlates += 8 * toneGrid.columns * toneGrid.rows * count;
        if (tonePlates > capped) {
          fail(at, "the plates of the theme's tone stills and parts would take " + tonePlates + " bytes, over the "
            + capped + " they may take" + (density === 1 ? "" : " in density " + density)
            + " (each a frame of " + 8 * toneGrid.columns * toneGrid.rows + ")");
        }
      }
      // The layer's lattice: the tone grid in blocks of `step`, a last partial block lying inside.
      const across = Math.ceil(toneGrid.columns / step), down = Math.ceil(toneGrid.rows / step);
      const cell = Object.freeze({width: toneGrid.cell.width * step, height: toneGrid.cell.height * step});
      const frameCells = Math.floor(GLYPH_TONE_FRAME_CELLS * density * density * area);
      const capped = kind === "loop" || kind === "clip";
      const bytes = cellBytes(), frames = [];
      // The surfaces its cells lay, for its emit follow (F4).
      const laid = new Set();
      const owner = "tone " + kind + " " + show(layerName);
      drawing = owner;
      try {
        for (let k = 0; k < count; k++) {
          if (!wanted(k)) { frames.push([0, 0]); continue; }
          const here = owner + " frame " + k;
          // The frame's tone cells by place, the last write to a place winning.
          const placed = new Map();
          let open = true;
          const refuse = (word) => () => fail(here + ", " + word, "a tone layer lays tone cells with f.tone; put, shade "
            + "and light belong to a layer of cells");
          const api = Object.freeze({
            density, columns: across, rows: down, cell,
            x: (column) => (number(column, here + ", x", "a column") + 0.5) * cell.width,
            y: (row) => (number(row, here + ", y", "a row") + 0.5) * cell.height,
            column: (x) => Math.floor(number(x, here + ", column", "x") / cell.width),
            row: (y) => Math.floor(number(y, here + ", row", "y") / cell.height),
            // A tone cell at (column, row) of the layer's lattice: `surface` a handle from g.surface, `tone` 0...1 kept
            // to 255 steps, `coverage` 0...1 kept to 15 steps (1 when not given: a full cell; less sinks into what lies
            // under it). A lift's cell is {tone} alone, the tone it adds. A place outside the lattice is refused.
            tone(column, row, given) {
              const at = here + ", tone";
              if (!open) fail(at, "a frame's f works only while its draw runs");
              whole(column, at, "a column");
              whole(row, at, "a row");
              if (lift) fields(given, ["tone"], at, "a lift's tone cell");
              else fields(given, ["surface", "tone", "coverage"], at, "a tone cell");
              const value = Math.round(within(given.tone, 0, 1, at, "a tone") * 255);
              // A lift's cell is surface 0 and coverage 15 (F11).
              let surface = 0, coverage = 15;
              if (!lift) {
                if (!surfaceIndex.has(given.surface)) {
                  fail(at, "surface is a handle made with g.surface, not " + show(given.surface));
                }
                surface = surfaceIndex.get(given.surface);
                if (given.coverage !== undefined) coverage = Math.round(within(given.coverage, 0, 1, at, "a coverage") * 15);
              }
              if (column < 0 || column >= across || row < 0 || row >= down) {
                fail(at, "column " + column + ", row " + row + " lies outside the " + across + " × " + down
                  + " tone cells of the layer's steps of " + step);
              }
              // R1's 48 bits: the column's low 11, row 13, tone 8, the surface's low 5, coverage 4, the surface's sixth
              // bit (41) and the column's high 3 (42–44, R9, R10), the rest clear.
              const lo = ((column & 0x7ff) | row << 11 | value << 24) >>> 0;
              const hi = (surface & 31) | coverage << 5 | (surface >> 5) << 9 | (column >> 11) << 10;
              placed.set(row * across + column, hi * TWO_32 + lo);
            },
            put: refuse("put"), shade: refuse("shade"), light: refuse("light"),
          });
          try {
            draw(api, k);
          } finally {
            open = false;
            for (const record of placed.values()) {
              bytes.push(record);
              if (!lift) {
                const hi = Math.floor(record / TWO_32);
                laid.add((hi & 31) | (hi >> 9 & 1) << 5);
              }
            }
            frames.push([0, placed.size]);
          }
          if (capped && placed.size > frameCells) {
            fail(here, "draws " + placed.size + " tone cells, over the " + frameCells + " a frame may draw"
              + (density === 1 ? "" : " in density " + density));
          }
        }
      } finally {
        drawing = null;
      }
      const entry = {
        head: {layer: layerName, kind, every, frames, tone: lift ? {step, lift: true} : {step}}, bytes: bytes.buffer(),
        owner, feeding: {reaches: new Set(), emits: false}, laid,
      };
      return layerHandle(entry, layerName, owner, chain, kind === "parts", false, true);
    }

    // What a cloud may give, and what a cloud's point.
    const CLOUD_KEYS = ["camera", "unit", "fog", "sizeAt", "light", "ambient", "back", "lit", "chars", "tone", "front", "gloss",
      "pivot", "rides"];

    // The pivot a cloud turns and tilts about (R1): its own, else its camera's turn's [x, z] at height 0, else the
    // origin; as a string, so that two may be compared.
    function heldPivot(pivot, camera) {
      const turn = camera.motion !== undefined && camera.motion.kind === "turn" ? camera.motion.pivot : undefined;
      return JSON.stringify(pivot !== undefined ? pivot : turn !== undefined ? [turn[0], 0, turn[1]] : [0, 0, 0]);
    }

    // The step an angle in degrees is drawn at, in sixteenths of a degree within one turn, as GlyphAngle.step takes
    // it (R3): brought within a turn by its remainder, then rounded half away from zero as Swift's rounded() does.
    function angleStep(degrees) {
      const within = (Number.isFinite(degrees) ? degrees : 0) % 360;
      const step = Math.sign(within) * Math.round(Math.abs(within * 16));
      return ((step % 5760) + 5760) % 5760;
    }

    // The cosine and sine of a step, as __cospi and __sinpi of its degrees / 180 give them: exact on the quarter
    // turns, so that 90 is straight up to the bit.
    function stepTurn(step) {
      if (step % 1440 === 0) return [[1, 0], [0, 1], [-1, 0], [0, -1]][step / 1440];
      const radians = step / 16 * Math.PI / 180;
      return [Math.cos(radians), Math.sin(radians)];
    }

    // Where point p of a cloud seen through `camera` lands on this form's canvas, turned by `turn` and tilted by
    // `tilt` degrees about `pivot`: g.project's arithmetic, step for step the engine's in GlyphClouds.view
    // (Sources/SceneEngine/Glyphs/GlyphClouds.swift) and glyphCloudSee (Sources/SceneEngine/Shaders/GlyphShared.h).
    function projected(camera, p, turn, tilt, pivot) {
      const bounded = (value, low, high) => Number.isFinite(value) ? Math.min(Math.max(value, low), high) : low;
      const reach = (v) => v.map((n) => bounded(n, -GLYPH_CLOUD_REACH, GLYPH_CLOUD_REACH));
      const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
      const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
      const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
      // The camera held to its bounds, as GlyphClouds.view holds it: eye and look within the reach; an eye nearer its
      // look than the least distance moved back along −z; a view steeper than the bound levelled about look. g.camera
      // refuses a camera outside them, so these leave a camera made there as it is.
      let eye = reach(camera.eye);
      const look = reach(camera.look);
      let toLook = sub(look, eye);
      let distance = Math.sqrt(dot(toLook, toLook));
      if (!(distance >= GLYPH_CLOUD_LOOK)) {
        distance = GLYPH_CLOUD_LOOK;
        eye = [look[0], look[1], look[2] - distance];
        toLook = sub(look, eye);
      }
      let forward = toLook.map((n) => n / distance);
      if (Math.abs(forward[1]) > GLYPH_CLOUD_STEEP) {
        const flat = Math.sqrt(forward[0] * forward[0] + forward[2] * forward[2]);
        const heading = flat > 1e-9 ? [forward[0] / flat, forward[2] / flat] : [0, 1];
        const level = Math.sqrt(1 - GLYPH_CLOUD_STEEP * GLYPH_CLOUD_STEEP);
        forward = [heading[0] * level, forward[1] < 0 ? -GLYPH_CLOUD_STEEP : GLYPH_CLOUD_STEEP, heading[1] * level];
        eye = sub(look, forward.map((n) => n * distance));
      }
      // Left-handed, as GlyphClouds.view makes them: right is the world's up crossed with forward, up is forward
      // crossed with right.
      const across = cross([0, 1, 0], forward);
      const length = Math.sqrt(dot(across, across));
      const right = across.map((n) => n / length);
      const up = cross(forward, right);
      // The focal length over the canvas's height and the bounded field of view, and where look lands (the lens row).
      const fov = bounded(camera.fov, GLYPH_CLOUD_FOV[0], GLYPH_CLOUD_FOV[1]) * Math.PI / 180;
      const focal = height / 2 / Math.tan(fov / 2);
      const centre = [bounded(camera.centre[0], 0, width), bounded(camera.centre[1], 0, height)];
      // The pose about the pivot (R2), at the angles' steps as GlyphScene hands them to the view (R3, R5) and with
      // their cosines and sines as the view's tilt and turn rows hold them: glyphCloudSee tilts first about the x axis,
      // then turns about the vertical one.
      const [turnCos, turnSin] = stepTurn(angleStep(turn));
      const [tiltCos, tiltSin] = stepTurn(angleStep(tilt));
      const off = [p[0] - pivot[0], p[2] - pivot[2]];
      const rise = p[1] - pivot[1];
      const tilted = [rise * tiltCos - off[1] * tiltSin, rise * tiltSin + off[1] * tiltCos];
      const y = pivot[1] + tilted[0];
      off[1] = tilted[1];
      const posed = [pivot[0] + turnCos * off[0] - turnSin * off[1], y, pivot[2] + turnSin * off[0] + turnCos * off[1]];
      // Seen from the eye: at or behind it, no place (glyphCloudSee's depth test without a cloud's sizeAt).
      const v = sub(posed, eye);
      const depth = dot(v, forward);
      if (!(depth > 0)) return {depth};
      // Where it lands, in points from the canvas's top-left (glyphCloudSee's `seen`).
      return {x: centre[0] + dot(v, right) / depth * focal, y: centre[1] - dot(v, up) / depth * focal, depth};
    }
    const CLOUD_POINT_KEYS = ["ink", "size", "light", "normal", "emit", "chars"];
    // A point of a cloud in tone: its colour is its surface's ramp at its tone (F3), and it is one tone cell whatever
    // its size, so it takes no ink, size, emit or material.
    const TONE_POINT_KEYS = ["light", "normal", "tone"];

    // Seconds kept to the nearest tick, and held to the ticks `bounds` (the calm's), the message in seconds.
    function periodTicks(value, bounds, at, what) {
      number(value, at, what);
      const ticks = Math.round(value * GLYPH_TICKS);
      if (ticks < bounds[0] || ticks > bounds[1]) {
        fail(at, what + " is " + bounds[0] / GLYPH_TICKS + "..." + bounds[1] / GLYPH_TICKS + " s, not " + value);
      }
      return ticks;
    }

    // A list of `count` finite numbers each within ±`reach` (or `low`...`high`).
    function numbersWithin(value, count, low, high, at, what) {
      list(value, count, count, at, what);
      return value.map((n, k) => within(n, low, high, at, what + "[" + k + "]"));
    }

    // A material made of {among, gain, dim, ground} (R1): `among` a string of the theme's characters, the darkest
    // first, each once, at least one; `gain` 0.01...64 (1); `dim` 0...1 (0.4); `ground` an ink, or none. One already
    // made of the same numbers is given again.
    function materialMade(given, at) {
      if (chars === undefined) {
        fail(at, "a material draws the theme's characters; give the theme's characters as chars in cozy.glyphs");
      }
      fields(given, ["among", "gain", "dim", "ground"], at, "a material");
      if (typeof given.among !== "string") {
        throw new TypeError(at + ": among is a string of the theme's characters, the darkest first, not " + show(given.among));
      }
      const among = Array.from(given.among).map((ch) => chars.index(ch, at + ", among"));
      if (among.length === 0) fail(at, "among has no character; a material has at least one");
      among.forEach((i, k) => {
        if (among.indexOf(i) !== k) fail(at, "among: " + show(Array.from(given.among)[k]) + " is there twice");
      });
      const made = {
        among,
        gain: given.gain === undefined ? GLYPH_CLOUD_GAIN : within(given.gain, GLYPH_CLOUD_CHAR_GAIN[0], GLYPH_CLOUD_CHAR_GAIN[1], at, "gain"),
        dim: given.dim === undefined ? GLYPH_CLOUD_DIM : within(given.dim, 0, 1, at, "dim"),
      };
      if (given.ground !== undefined) made.ground = inkIn(given.ground, at + ", ground");
      const numbers = JSON.stringify([made.among, made.gain, made.dim, made.ground === undefined ? null : made.ground]);
      const known = materialByNumbers.get(numbers);
      if (known !== undefined) return known;
      if (materials.length >= GLYPH_MATERIALS) {
        fail(at, "a theme has at most " + GLYPH_MATERIALS + " materials, and this would be the " + (materials.length + 1) + "th");
      }
      const handle = Object.freeze({among: Array.from(given.among).join(""), gain: made.gain, dim: made.dim, ground: made.ground});
      materialIndex.set(handle, materials.length);
      materialByNumbers.set(numbers, handle);
      materials.push(made);
      return handle;
    }

    // A cloud layer: one frame whose points are the layer's cells, drawn once with c.point(x, y, z, {...}); the
    // shining points come first, in the order they were given, and the rest after them in theirs.
    function cloudLayer(layerName, options, draw, at, chain) {
      if (typeof draw !== "function") throw new TypeError(at + ": draw is a function, not " + show(draw));
      fields(options, CLOUD_KEYS, at, "a cloud");
      // A shine belongs to a surface, and a front to a cloud in tone (F14).
      if (options.gloss !== undefined) {
        fail(at, "a cloud has no gloss; a cloud in tone shines by its surface's gloss, given in g.surface");
      }
      if (options.chars !== undefined && options.tone !== undefined) {
        fail(at, "a cloud is gathered in characters (chars) or in tone (tone), not both");
      }
      if (options.front !== undefined && options.tone === undefined) {
        fail(at, "a front belongs to a cloud in tone; give the cloud its surface as tone");
      }
      if (!cameras.has(options.camera)) fail(at, "a cloud has a camera, made with g.camera, not " + show(options.camera));
      const camera = options.camera;
      const unit = options.unit === undefined ? 1 / 1024 : within(options.unit, GLYPH_CLOUD_UNIT[0], GLYPH_CLOUD_UNIT[1], at, "unit");
      const fog = options.fog === undefined ? [0, 1024] : list(options.fog, 2, 2, at, "fog");
      within(fog[0], GLYPH_CLOUD_FOG_START[0], GLYPH_CLOUD_FOG_START[1], at, "the fog's start");
      within(fog[1], GLYPH_CLOUD_FOG_LENGTH[0], GLYPH_CLOUD_FOG_LENGTH[1], at, "the fog's length");
      const sizeAt = within(options.sizeAt, GLYPH_CLOUD_SIZE_AT[0], GLYPH_CLOUD_SIZE_AT[1], at, "sizeAt");
      let light;
      if (options.light !== undefined) {
        light = numbersWithin(options.light, 3, -GLYPH_CLOUD_LIGHT_REACH, GLYPH_CLOUD_LIGHT_REACH, at, "light");
        if (!(light.reduce((sum, n) => sum + n * n, 0) ** 0.5 >= GLYPH_CLOUD_LIGHT_LENGTH)) {
          fail(at, "light is shorter than " + GLYPH_CLOUD_LIGHT_LENGTH + ", it has no direction");
        }
      }
      const ambient = options.ambient === undefined ? 0 : within(options.ambient, 0, 1, at, "ambient");
      const back = options.back === undefined ? 1 : within(options.back, 0, 1, at, "back");
      const lit = options.lit === undefined ? 0 : within(options.lit, 0, 1, at, "lit");
      // The point a turn and a tilt follow turn the cloud about, [x, y, z] within ±512, over the camera's turn's pivot
      // when it turns (R1); and the cloud it rides, a handle from g.cloud of an earlier cloud on the same camera and
      // pivot that rides nothing. Whether the ridden tilts or turns at all is held in g.doc().
      let pivot, ridden;
      if (options.pivot !== undefined) {
        pivot = numbersWithin(options.pivot, 3, -GLYPH_CLOUD_REACH, GLYPH_CLOUD_REACH, at, "pivot");
        const turn = camera.motion !== undefined && camera.motion.kind === "turn" ? camera.motion.pivot : undefined;
        if (turn !== undefined && (pivot[0] !== turn[0] || pivot[2] !== turn[1])) {
          fail(at, "pivot [" + pivot.join(", ") + "] is not over the camera's turn's pivot [" + turn.join(", ")
            + "]; the two agree in x and z");
        }
      }
      if (options.rides !== undefined) {
        ridden = cloudEntries.get(options.rides);
        if (ridden === undefined) fail(at, "rides a cloud's handle, made with g.cloud, not " + show(options.rides));
        const riddenName = show(ridden.head.layer);
        if (ridden.head.cloud.rides !== undefined) {
          fail(at, "rides " + riddenName + ", which rides " + show(ridden.head.cloud.rides) + "; a cloud rides one that "
            + "rides nothing");
        }
        const view = (c) => JSON.stringify([c.eye, c.look, c.fov, c.centre, c.motion === undefined ? null : c.motion]);
        if (view(camera) !== view(ridden.camera)) {
          fail(at, "rides " + riddenName + ", whose camera is not this cloud's; a rider is seen through the ridden's camera");
        }
        if (heldPivot(pivot, camera) !== heldPivot(ridden.pivot, ridden.camera)) {
          fail(at, "rides " + riddenName + ", whose pivot " + heldPivot(ridden.pivot, ridden.camera) + " is not this "
            + "cloud's " + heldPivot(pivot, camera) + "; a rider turns about the ridden's");
        }
      }
      // The material its points are drawn in when they name none (R1): a handle from g.material, or {among, gain, dim,
      // ground} written here, which makes one. Without it the cloud is drawn as dots.
      let material;
      if (options.chars !== undefined) {
        material = materialIndex.has(options.chars) ? materialIndex.get(options.chars)
          : materialIndex.get(materialMade(options.chars, at + ", chars"));
      }
      // A cloud in tone (R10): `tone` the surface its points are gathered in when they name none, a handle from
      // g.surface; and its front, {points, lift, emit}, the last `points` of those it draws, their tone raised by `lift`
      // 0...1, feeding the glow with {strength 0...4, reach} in their surface's ramp ink when it has an emit.
      let surface, front;
      if (options.tone !== undefined) {
        if (tone === null) fail(at, "a cloud in tone is gathered to tone cells, and the canvas has no tone; give it one in cozy.glyphs");
        if (!surfaceIndex.has(options.tone)) fail(at, "tone is a surface made with g.surface, not " + show(options.tone));
        surface = surfaceIndex.get(options.tone);
        if (options.front !== undefined) {
          const here = at + " front";
          fields(options.front, ["points", "lift", "emit"], here, "a front");
          front = {
            points: wholeWithin(options.front.points, 0, GLYPH_CHAR_CLOUDS_THEME, here, "the points"),
            lift: within(options.front.lift, 0, 1, here, "the lift"),
          };
          if (options.front.emit !== undefined) {
            fields(options.front.emit, ["strength", "reach"], here + " emit", "an emit");
            front.emit = {
              strength: within(options.front.emit.strength, 0, GLYPH_EMIT, here + " emit", "the strength"),
              reach: oneOf(options.front.emit.reach, GLYPH_REACHES, here + " emit", "a reach of the glow"),
            };
          }
        }
      }
      const gathered = material !== undefined || surface !== undefined;

      const owner = "cloud " + show(layerName);
      const shining = cloudBytes(), plain = cloudBytes();
      let count = 0, emitters = 0, cover = 0, open = true;
      const api = Object.freeze({
        // A point at (x, y, z) in world units, kept to steps of the cloud's unit: `ink`, `size` in points an eighth to
        // 31.875 (kept to the nearest eighth), `light` 0...1 (1), `normal` [x, y, z] of any length over 0 (none for a
        // flat point), `emit: true` for a point that shines, and in a cloud in characters `chars`, a material from
        // g.material the point is drawn in (the cloud's when not given). A point of a cloud in tone is {light, normal,
        // tone}, `tone` a surface from g.surface it is gathered in (the cloud's when not given).
        point(x, y, z, given) {
          const here = owner + ", point " + count;
          if (!open) fail(here, "a cloud's c works only while its draw runs");
          if (!gathered) {
            if (count >= GLYPH_CLOUD_POINTS) {
              fail(here, "a cloud of dots holds at most " + GLYPH_CLOUD_POINTS + " points, and this would be the "
                + (count + 1) + "th; a cloud in characters (chars) or in tone may hold more");
            }
          } else if (count >= GLYPH_CHAR_CLOUDS_THEME) {
            fail(here, "a cloud in " + (surface === undefined ? "characters" : "tone") + " holds at most "
              + GLYPH_CHAR_CLOUDS_THEME + " points, and this would be the " + (count + 1) + "th");
          }
          const reach = GLYPH_CLOUD_STEPS * unit;
          const place = [x, y, z].map((value, k) => {
            number(value, here, "xyz"[k]);
            const steps = Math.round(value / unit);
            if (Math.abs(steps) > GLYPH_CLOUD_STEPS) {
              fail(here, "xyz"[k] + " is within ±" + reach + " (" + GLYPH_CLOUD_STEPS + " steps of the unit " + unit + "), not " + value);
            }
            return steps & 0xffff;
          });
          const keys = surface === undefined ? CLOUD_POINT_KEYS : TONE_POINT_KEYS;
          if (!isObject(given)) throw new TypeError(here + ": a point is {" + keys.join(", ") + "}, not " + show(given));
          for (const key in given) {
            if (surface !== undefined && CLOUD_POINT_KEYS.includes(key) && !keys.includes(key)) {
              fail(here, "a point of a cloud in tone takes no " + key + "; its surface's ramp gives its colour and a "
                + "point is one tone cell (it has " + keys.join(", ") + ")");
            }
            if (!keys.includes(key)) {
              fail(here, "unknown key " + show(key) + "; a cloud's point has " + keys.join(", "));
            }
          }
          if (surface === undefined && given.tone !== undefined) {
            fail(here, "tone is given to a point of a cloud not in tone; give the cloud its surface as tone");
          }
          // A point in tone is written with ink 0 and a size of one point, which the gather to tone does not read.
          const ink = surface === undefined ? inkIn(given.ink, here) : 0;
          if (ink > 4095) fail(here, "ink " + ink + " is past the 4096 a point holds");
          const size = surface !== undefined ? 8
            : Math.round(within(given.size, GLYPH_CLOUD_SIZE[0], GLYPH_CLOUD_SIZE[1], here, "a size", " pt") * 8);
          const lights = given.light === undefined ? 255 : Math.round(within(given.light, 0, 1, here, "light") * 255);
          let rest = 1 << 12;
          if (given.normal !== undefined) {
            list(given.normal, 3, 3, here, "a normal");
            const [nx, ny, nz] = given.normal.map((value, k) => number(value, here, "the normal's " + "xyz"[k]));
            const sum = Math.abs(nx) + Math.abs(ny) + Math.abs(nz);
            if (!(sum > 0) || !Number.isFinite(sum)) fail(here, "a normal has a length over 0, not [" + given.normal.join(", ") + "]");
            rest = cloudCode(nx, ny, nz) * 262144;
          }
          // The five bits name the point's material in a cloud in characters and its surface in a cloud in tone; a
          // surface's sixth bit stands in bit 11, the ink's highest, free since a point in tone has ink 0 (R9).
          let named = surface === undefined ? material : surface;
          if (given.tone !== undefined) {
            if (!surfaceIndex.has(given.tone)) fail(here, "tone is a surface made with g.surface, not " + show(given.tone));
            named = surfaceIndex.get(given.tone);
          }
          if (given.chars !== undefined) {
            if (material === undefined) {
              fail(here, "chars is given to a point of a cloud of dots; give the cloud chars to draw it in characters");
            }
            if (!materialIndex.has(given.chars)) {
              fail(here, "chars is a material made with g.material, not " + show(given.chars));
            }
            named = materialIndex.get(given.chars);
          }
          if (named !== undefined) rest += (named & 31) * 8192 + (named >> 5) * 2048;
          const shines = given.emit === undefined ? false : flag(given.emit, here, "emit");
          if (shines && emitters >= GLYPH_CLOUD_POINTS) {
            fail(here, "a cloud has at most " + GLYPH_CLOUD_POINTS + " shining points, and this would be the "
              + (emitters + 1) + "th");
          }
          // A point gathered (in characters or in tone) that does not shine covers nothing; the theme's sum is g.doc()'s.
          const area = shines ? (size / 8) * (size / 8) * 9 : !gathered ? (size / 8) * (size / 8) : 0;
          if (cover + area > cloudCap) {
            fail(here, "a theme's clouds cover at most " + cloudCap + " pt² at their points' own size (a shining point "
              + "nine times its area), and this point would take this cloud alone to " + (cover + area) + " pt²");
          }
          cover += area;
          (shines ? shining : plain).push(
            (place[0] | place[1] << 16) >>> 0, (place[2] | lights << 16 | size << 24) >>> 0, ink + rest);
          if (shines) emitters++;
          count++;
        },
      });
      drawing = owner;
      try {
        draw(api);
      } finally {
        open = false;
        drawing = null;
      }
      if (count === 0) fail(owner, "a cloud has at least one point");
      if (front !== undefined && front.points > count) {
        fail(at + " front", "a front of " + front.points + " points, and the cloud draws " + count);
      }
      const first = shining.bytes(), rest = plain.bytes(), bytes = new Uint8Array(first.length + rest.length);
      bytes.set(first);
      bytes.set(rest, first.length);
      const head = {
        unit, eye: camera.eye.slice(), look: camera.look.slice(), fov: camera.fov, centre: camera.centre.slice(), fog: fog.slice(), sizeAt,
        ambient, back, lit, emitters,
      };
      if (light !== undefined) head.light = light;
      if (material !== undefined) head.chars = true;
      if (surface !== undefined) head.tone = true;
      if (front !== undefined) head.front = front;
      if (pivot !== undefined) head.pivot = pivot.slice();
      if (ridden !== undefined) head.rides = ridden.head.layer;
      if (camera.motion !== undefined) {
        head.motion = Object.assign({}, camera.motion);
        for (const key of ["pivot", "along"]) if (head.motion[key]) head.motion[key] = head.motion[key].slice();
      }
      const entry = {
        head: {layer: layerName, kind: "still", every: 1, frames: [[0, count]], cloud: head}, bytes: bytes.buffer, owner,
        feeding: {reaches: new Set(), emits: false}, at, camera, pivot, ridden,
        // What the cloud holds against the theme's caps on points and area, which g.doc() sums by the stack's places.
        points: {dots: gathered ? 0 : count, gathered: gathered ? count : 0, cover},
      };
      const handle = layerHandle(entry, layerName, owner, chain, true, true, surface !== undefined);
      cloudEntries.set(handle, entry);
      return handle;
    }

    // A loop's or a clip's frames: `seconds` at 24 ticks a second, each frame held `every` ticks.
    function timed(timing, at) {
      fields(timing, ["seconds", "every"], at, "the timing");
      const every = wholeWithin(timing.every, 1, GLYPH_EVERY, at, "every");
      const seconds = number(timing.seconds, at, "seconds");
      const count = Math.round(seconds * GLYPH_TICKS / every);
      if (!(count >= 1) || Math.abs(count - seconds * GLYPH_TICKS / every) > 1e-9) {
        fail(at, seconds + " s is not a whole number of frames of " + every + " tick" + (every === 1 ? "" : "s"));
      }
      return {every, count};
    }

    // A field's entry onto the stack, and its handle: when it shows, and which of its numbers follow the world.
    function field(head, here, chain) {
      const entry = {head};
      stack.push(entry);
      names.add(head.name);
      thingRows.things["field:" + head.name] = chain;
      const handle = {
        when(...given) {
          if (entry.head.when !== undefined) fail(here + ".when", "is given once");
          entry.head.when = atoms(given, here + ".when");
          return handle;
        },
        // One of the field's numbers (a waves field's live, a particles field's count and velocity, the latter a
        // factor on both of its numbers) moved by the wind (m/s) or the cover (0...1): from `from` to `to` as it goes
        // from `between[0]` to `between[1]`. Or, with a `line`, {param, of, line, inertia} as a layer's follow takes
        // them, `param` in place of `what` (R24): live 0...1, count 0...the field's cap, velocity any; a waves field's
        // live follows only the world's numbers (the moon's, the wind and the cover, F7), since it flows the same in
        // every window.
        follows(follow) {
          const f = here + ".follows";
          const params = head.field === "waves@1" ? ["live"] : head.field === "particles@1" ? ["count", "velocity"] : [];
          if (isObject(follow) && follow.line !== undefined) {
            fields(follow, ["param", "of", "line", "inertia"], f, "a follow");
            const param = name(follow.param, f, "param");
            if (!params.includes(param)) fail(f, "follows " + param + ", which the field does not have");
            const made = Object.assign({param}, followMade(follow, f));
            if (head.field === "waves@1" && !(typeof made.of === "string" && GLYPH_WORLDS_NUMBERS.includes(made.of))) {
              fail(f, "follows live by what is not the world's; a waves field's live follows only the world's numbers: "
                + GLYPH_WORLDS_NUMBERS.join(", "));
            }
            const top = param === "live" ? 1 : param === "count" ? (head.params.free ? grainCap : particleCap) : null;
            if (top !== null) {
              made.line.forEach((point, k) => within(point[1], 0, top, f, "the line's point " + k + "'s value"));
            }
            (entry.head.follows = entry.head.follows || []).push(made);
            return handle;
          }
          fields(follow, ["of", "param", "from", "to", "between"], f, "a follow");
          list(follow.between, 2, 2, f, "between");
          const made = {
            of: oneOf(follow.of, ["wind", "cover"], f, "what a field follows"), param: name(follow.param, f, "param"),
            from: number(follow.from, f, "from"), to: number(follow.to, f, "to"),
            low: number(follow.between[0], f, "between's low"), high: number(follow.between[1], f, "between's high"),
          };
          if (!(made.low < made.high)) fail(f, "between is [low, high], low under high");
          if (!params.includes(made.param)) fail(f, "follows " + made.param + ", which the field does not have");
          (entry.head.follows = entry.head.follows || []).push(made);
          return handle;
        },
      };
      return Object.freeze(handle);
    }

    // One of the theme's inks, by number.
    function inkIn(value, where) {
      const ink = whole(value, where, "an ink");
      if (ink < 0 || ink >= inks.length) fail(where, "ink " + ink + " is not one of the theme's; make it with g.ink");
      return ink;
    }

    const all = () => true;

    // Which of a loop's frames a bake draws: all, or with COZY_GLYPH_TICKS the frames those ticks show, as
    // GlyphPlayer.loopFrame finds them; one round of ticks shows every frame.
    function shownFrames(every, count) {
      if (GLYPH_SHOWN === null) return all;
      const shown = new Set();
      const [first, last] = GLYPH_SHOWN;
      for (let tick = first; tick <= Math.min(last, first + count * every - 1); tick++) {
        shown.add(((Math.trunc(tick / every) % count) + count) % count);
      }
      return (k) => shown.has(k);
    }

    const g = {
      // The density this run builds and its canvas: its columns and rows, its cell {width, height} in the theme's
      // points, a cell's centre in points from the canvas's top-left (x, y), and the cell a point lies in (column, row).
      density, columns: denseColumns, rows: denseRows, cell: denseCell,
      x: grid.x, y: grid.y, column: grid.column, row: grid.row,

      // The form this run builds, "strip" or "screen", and where the eye rests on a screen canvas, [x, y] as shares
      // of it (null on a strip canvas).
      form, focus: onScreen ? Object.freeze(head.canvas.focus.slice()) : null,

      // The theme's characters, as the bake drew them (undefined in a theme without chars): `set`, `count`,
      // `index(ch)` (its place in the set, or -1), `shape(ch)` (its coverage over the six boxes of its cell, two
      // across and three down from the top-left, each over the most any of the set has there) and `cover(ch)` (its
      // coverage of the whole cell, 0...1).
      chars: chars === undefined ? undefined : chars.api,

      // The glyph rim by the sun's elevation: [[elevation, alpha], …], rising.
      rim(given) {
        const at = "g.rim";
        if (rim !== null) fail(at, "the rim is given once");
        list(given, 1, CAPS.paletteStops, at, "the rim's stops");
        const made = given.map((stop, k) => {
          const here = at + " stop " + k;
          if (!Array.isArray(stop) || stop.length !== 2) fail(here, "a stop is [elevation, alpha]");
          return {elevation: number(stop[0], here, "an elevation"), alpha: within(stop[1], 0, 1, here, "an alpha")};
        });
        elevations(made.map((stop) => stop.elevation), at);
        rim = made;
      },

      // The glow the theme's feeding lights and emitting puts spread over the cells around them: a near reach
      // {reach 3...16 pt, gain 0...16}, a wide one {reach 16...64 pt, gain}, or both, and haze 0...1 (0 when not
      // given), how much the light lies on the empty ground too.
      glow(given) {
        const at = "g.glow";
        if (glow !== null) fail(at, "the glow is given once");
        fields(given, ["near", "wide", "haze"], at, "a glow");
        const made = {haze: given.haze === undefined ? 0 : within(given.haze, 0, 1, at, "haze")};
        for (const reach of GLYPH_REACHES) {
          if (given[reach] === undefined) continue;
          const here = at + " " + reach;
          fields(given[reach], ["reach", "gain"], here, "a reach");
          const [low, high] = GLYPH_REACH[reach];
          made[reach] = {
            reach: within(given[reach].reach, low, high, here, "the reach", " pt"),
            gain: within(given[reach].gain, 0, GLYPH_GAIN, here, "the gain"),
          };
        }
        if (made.near === undefined && made.wide === undefined) fail(at, "a glow has a near reach, a wide one or both");
        glow = made;
      },

      // The palette's steps by the sun: [{elevation, side, light}, …], `light` that step's daylight "#rrggbb", which
      // g.lit multiplies by. The stops that hold for each side of the sun (both, and that side) go up by elevation.
      stops(given) {
        const at = "g.stops";
        if (stops !== null) fail(at, "the stops are given once");
        list(given, 1, 8, at, "the stops");
        const made = given.map((stop, k) => {
          const here = at + " stop " + k;
          fields(stop, ["elevation", "side", "light"], here, "a stop");
          return {
            elevation: within(stop.elevation, -90, 90, here, "an elevation"),
            side: stop.side === undefined ? "both" : oneOf(stop.side, GLYPH_SIDES, here, "a side"),
            light: color(stop.light, here + " light"),
          };
        });
        for (const side of ["rising", "setting"]) {
          const held = made.filter((stop) => stop.side === "both" || stop.side === side);
          if (held.length === 0) fail(at, "no stop holds for the " + side + " sun; a stop is both, rising or setting");
          elevations(held.map((stop) => stop.elevation), at + " (the " + side + " sun)");
        }
        stops = made;
      },

      // An ink: one colour a stop, or one colour for all; its number. Equal inks are one.
      ink(colours) {
        return inkOf(colours, "g.ink");
      },

      // An ink that is `colour` times each stop's light, by `share` 0...1: at 0 the colour itself, at 1 the colour
      // times the light.
      lit(colour, share) {
        const at = "g.lit";
        if (stops === null) fail(at, "give the stops with g.stops before any ink");
        const rgb = channels(color(colour, at));
        within(share, 0, 1, at, "the share");
        return inkOf(stops.map((stop) => {
          const light = channels(stop.light);
          return hexOf(rgb.map((c, k) => c * (1 - share + share * light[k] / 255)));
        }), at);
      },

      // A field of travelling waves (`waves@1`): its waves {kx, ky, speed, slope, phase}, a caustic of four numbers,
      // live, spark and dashBelow 0...1, and four inks. `drops: {rate, life, speed, wavelength, strength}` scatters the
      // rings of falling drops over it: `rate` drops a second over 100 × 100 cells (0...200), each ring living `life`
      // seconds (0.2...4), growing `speed` cells a second (1...40), a wave train `wavelength` cells long (1...12), its
      // slope added to the waves' times `strength` (0...8); a rate or a strength of 0 is no rings. One place of the
      // water holds at most 4 rings at once: life × rate × (the larger of 8 and speed × life + wavelength)² / 10 000.
      waves(params) {
        const chain = chainHere();
        const at = "g.waves";
        fields(
          params, ["name", "waves", "caustic", "live", "inks", "spark", "dashBelow", "drops"], at, "a waves field");
        fresh(params.name, at);
        const here = "g.waves(" + show(params.name) + ")";
        list(params.waves, 1, 16, here, "the waves");
        const waves = params.waves.map((wave, k) => {
          const w = here + " wave " + k;
          fields(wave, ["kx", "ky", "speed", "slope", "phase"], w, "a wave");
          return {
            kx: number(wave.kx, w, "kx"), ky: number(wave.ky, w, "ky"), speed: number(wave.speed, w, "speed"),
            slope: number(wave.slope, w, "slope"), phase: number(wave.phase, w, "phase"),
          };
        });
        list(params.caustic, 4, 4, here, "the caustic");
        const caustic = params.caustic.map((c, k) => number(c, here, "caustic " + k));
        fields(params.inks, ["shallow", "middle", "deep", "glint"], here, "the inks");
        const inkAt = (key) => {
          const ink = whole(params.inks[key], here, "the " + key + " ink");
          if (ink < 0 || ink >= inks.length) fail(here, "ink " + ink + " is not one of the theme's; make it with g.ink");
          return ink;
        };
        const made = {
          waves, caustic, live: within(params.live, 0, 1, here, "live"),
          shallow: inkAt("shallow"), middle: inkAt("middle"), deep: inkAt("deep"), glint: inkAt("glint"),
          spark: within(params.spark, 0, 1, here, "spark"), dashBelow: within(params.dashBelow, 0, 1, here, "dashBelow"),
        };
        if (params.drops !== undefined) {
          const d = here + ".drops";
          const keys = ["rate", "life", "speed", "wavelength", "strength"];
          fields(params.drops, keys, d, "drops");
          const drops = {};
          for (const key of keys) {
            drops[key] = within(params.drops[key], GLYPH_DROPS[key][0], GLYPH_DROPS[key][1], d, "the " + key);
          }
          const coarse = Math.max(8, drops.speed * drops.life + drops.wavelength);
          const rings = drops.life * drops.rate * coarse * coarse / 10000;
          if (rings > GLYPH_RINGS) {
            fail(d, "they ask for " + rings + " rings at once in one place, where the water holds " + GLYPH_RINGS
              + "; lower the rate, the life or the speed");
          }
          made.drops = drops;
        }
        return field({field: "waves@1", name: params.name, params: made}, here, chain);
      },

      // A tone (`tone@1`): a gradient 0...1 over `length` cells from the canvas's top row, its left column or a
      // point [column, row], each cell taking the ramp's last step {at, ink, mark, size} at or under its value. A
      // step's size is 0...1, 1 when not given, a lens's its angle and weight instead; the steps rise in at. In a
      // canvas with a tone it may write tone instead (R2): `surface` a handle from g.surface and `tones` [[at, tone],
      // …], 2 to 8 pairs each 0...1 with at rising, in place of the ramp; the value is held flat outside them and
      // linear between, and it lays full cells of step 1 in that surface over the whole scene, on past the canvas.
      tone(params) {
        const chain = chainHere();
        const at = "g.tone";
        fields(params, ["name", "from", "length", "ramp", "surface", "tones"], at, "a tone");
        fresh(params.name, at);
        const here = "g.tone(" + show(params.name) + ")";
        let from;
        if (params.from === "top" || params.from === "left") {
          from = params.from;
        } else if (Array.isArray(params.from) && params.from.length === 2) {
          from = {column: whole(params.from[0], here, "from's column"), row: whole(params.from[1], here, "from's row")};
        } else {
          fail(here, "from is \"top\", \"left\" or [column, row], not " + show(params.from));
        }
        const length = number(params.length, here, "length");
        if (!(length > 0)) fail(here, "length is over 0, not " + length);
        if (params.tones !== undefined || params.surface !== undefined) {
          if (params.ramp !== undefined) fail(here, "both a ramp and tones; a tone field writes marks or tone, not both");
          if (tone === null) fail(here, "a tone field writes tone in tone cells, and the canvas has no tone; give it one in cozy.glyphs");
          if (!surfaceIndex.has(params.surface)) fail(here, "surface is a handle made with g.surface, not " + show(params.surface));
          if (!Array.isArray(params.tones)) throw new TypeError(here + ": tones is a list of [at, tone], not " + show(params.tones));
          if (params.tones.length < 2 || params.tones.length > GLYPH_RAMP) {
            fail(here, "tones has " + params.tones.length + " pairs, it has 2 to " + GLYPH_RAMP);
          }
          const tones = params.tones.map((pair, k) => {
            const s = here + " tones[" + k + "]";
            if (!Array.isArray(pair) || pair.length !== 2) fail(s, "a tone is a pair [at, tone], not " + show(pair));
            return [within(pair[0], 0, 1, s, "at"), within(pair[1], 0, 1, s, "a tone")];
          });
          for (let k = 1; k < tones.length; k++) {
            if (!(tones[k][0] > tones[k - 1][0])) fail(here, "the tones rise in at; tones[" + k + "] does not");
          }
          return field({field: "tone@1", name: params.name,
            params: {from, length, surface: surfaceIndex.get(params.surface), tones}}, here, chain);
        }
        list(params.ramp, 1, GLYPH_RAMP, here, "the ramp's steps");
        const ramp = params.ramp.map((step, k) => {
          const s = here + " step " + k;
          fields(step, ["at", "ink", "mark", "char", "size", "angle", "weight"], s, "a step");
          const {mark, size} = markAndSize(step, s);
          return {at: within(step.at, 0, 1, s, "at"), ink: inkIn(step.ink, s), mark, size};
        });
        for (let k = 1; k < ramp.length; k++) {
          if (!(ramp[k].at > ramp[k - 1].at)) fail(here, "the steps rise in at; step " + k + " does not");
        }
        return field({field: "tone@1", name: params.name, params: {from, length, ramp}}, here, chain);
      },

      // Particles (`particles@1`): `count` marks of one ink, each born in the area ({column, row, columns, rows} of
      // the canvas, or "scene" for the whole scene), moving at `velocity` [x, y] cells a second give or take
      // `spread`, living `life` seconds and born again; `over` draws them after the layers. Size 0...1, 1 when not
      // given, a lens's its angle and weight 0...3 instead. Count and velocity may follow the world (`follows`),
      // velocity as a factor on both. `fade: [in, out]` grows each in from nothing over that share of its life and out
      // over that share at its end (each 0...1, summing to at most 1); `tail` 1...4 draws it at as many times within
      // the tick, the earlier fainter; `along: true` turns its lens along its path (the path gives the angle); `sway:
      // {amount, period}` moves it sideways to its path, `amount` cells (0...16) over `period` seconds (0.5...120).
      // `free: {size, sizeSpread, add, weight, glow}` lets its grains lie anywhere, drawn over the marks as free marks
      // are: up to 4 096 of them, a dot, a lens, a square or a ring of `size` points over 0 to 32, each smaller by its
      // own share of `sizeSpread` 0...1 (0), `add` (false) and `weight` 0...7 (3) as a free mark's, and `glow:
      // {strength, reach}` feeding that reach of the theme's glow with their ink times `strength` 0...4. A free field
      // has no `over`, and its size and weight are given in `free`; a lens takes its angle, or turns along its path.
      particles(params) {
        const chain = chainHere();
        const at = "g.particles";
        fields(params, ["name", "count", "area", "velocity", "spread", "life", "mark", "char", "size", "angle", "weight",
          "ink", "over", "fade", "tail", "along", "sway", "free"], at, "a particles field");
        fresh(params.name, at);
        const here = "g.particles(" + show(params.name) + ")";
        list(params.velocity, 2, 2, here, "the velocity [x, y]");
        const life = number(params.life, here, "life");
        if (!(life >= 1 / GLYPH_TICKS)) fail(here, "life is at least a tick, 1/24 s, not " + life);
        const free = params.free !== undefined;
        // Free grains are their own marks, never a character; a grid field's may be one (R11).
        if (free && !GLYPH_FREE_MARKS.includes(params.mark)) {
          fail(here, "free grains are a " + GLYPH_FREE_MARKS.join(", a ") + ", not a " + params.mark);
        }
        const {mark, size} = markAndSize(params, here);
        if (free) {
          for (const key of ["over", "size", "weight"]) {
            if (params[key] !== undefined) fail(here, "free grains have no " + key + " beside free; give it in free");
          }
        }
        const made = {
          count: wholeWithin(params.count, 0, free ? grainCap : particleCap, here, "count"),
          velocity: params.velocity.map((v, k) => number(v, here, "the velocity's " + (k === 0 ? "x" : "y"))),
          spread: within(params.spread, 0, Number.MAX_VALUE, here, "spread"), life,
          mark, size,
          ink: inkIn(params.ink, here), over: params.over === undefined ? false : flag(params.over, here, "over"),
        };
        if (params.fade !== undefined) {
          list(params.fade, 2, 2, here, "the fade [in, out]");
          const fade = [within(params.fade[0], 0, 1, here, "the fade in"),
            within(params.fade[1], 0, 1, here, "the fade out")];
          if (fade[0] + fade[1] > 1) {
            fail(here, "the fade in and out sum to at most its life, 1, not " + (fade[0] + fade[1]));
          }
          made.fade = fade;
        }
        if (params.tail !== undefined) made.tail = wholeWithin(params.tail, 1, GLYPH_TAIL, here, "tail");
        if (params.along !== undefined) {
          made.along = flag(params.along, here, "along");
          if (made.along && mark !== GLYPH_MARKS.lens) {
            fail(here, "only a lens turns along its path, not a " + params.mark);
          }
          if (made.along && params.angle !== undefined) {
            fail(here, "a lens along its path takes its angle from it; give no angle");
          }
        }
        if (params.sway !== undefined) {
          fields(params.sway, ["amount", "period"], here, "the sway");
          made.sway = {
            amount: within(params.sway.amount, GLYPH_SWAY[0], GLYPH_SWAY[1], here, "the sway's amount", " cells"),
            period: within(
              params.sway.period, GLYPH_SWAY_PERIOD[0], GLYPH_SWAY_PERIOD[1], here, "the sway's period", " s"),
          };
        }
        if (free) {
          const given = params.free;
          fields(given, ["size", "sizeSpread", "add", "weight", "glow"], here + ".free", "free grains");
          const size = within(given.size, 0, GLYPH_FREE_POINTS, here + ".free", "a size", " pt");
          if (!(size > 0)) fail(here + ".free", "a size is over 0 pt, not " + size);
          made.free = {
            size,
            sizeSpread: given.sizeSpread === undefined ? 0 : within(given.sizeSpread, 0, 1, here + ".free", "sizeSpread"),
            add: given.add === undefined ? false : flag(given.add, here + ".free", "add"),
            weight: given.weight === undefined ? 3 : wholeWithin(given.weight, 0, 7, here + ".free", "a weight"),
          };
          if (given.glow !== undefined) {
            const g = here + ".free.glow";
            fields(given.glow, ["strength", "reach"], g, "a glow");
            made.free.glow = {
              strength: within(given.glow.strength, 0, GLYPH_EMIT, g, "strength"),
              reach: oneOf(given.glow.reach, GLYPH_REACHES, g, "a reach of the glow"),
            };
          }
        }
        if (params.area !== "scene") {
          fields(params.area, ["column", "row", "columns", "rows"], here, "the area, or \"scene\",");
          made.area = {};
          for (const key of ["column", "row", "columns", "rows"]) made.area[key] = whole(params.area[key], here, "the area's " + key);
        }
        return field({field: "particles@1", name: params.name, params: made}, here, chain);
      },

      // A layer of one frame.
      still(layerName, draw) {
        const chain = chainHere();
        const at = "g.still(" + show(layerName) + ")";
        fresh(layerName, at);
        return layer(layerName, "still", 1, 1, (f) => draw(f), at, chain, all);
      },

      // A layer whose frames go round: draw(f, k, t) draws frame k, t its seconds from the loop's start. It is called
      // for any k in any order, and must draw the same frame for the same k.
      loop(layerName, timing, draw) {
        const chain = chainHere();
        const at = "g.loop(" + show(layerName) + ")";
        fresh(layerName, at);
        const {every, count} = timed(timing, at);
        if (onScreen && every * count > GLYPH_SCREEN_LOOP_SECONDS * GLYPH_TICKS) {
          fail(at, (every * count / GLYPH_TICKS) + " s, over the " + GLYPH_SCREEN_LOOP_SECONDS
            + " s a loop in a screen form may play");
        }
        return layer(
          layerName, "loop", every, count, (f, k) => draw(f, k, k * every / GLYPH_TICKS), at, chain, shownFrames(every, count));
      },

      // A layer played once from its start when a layer enters or exits it: draw(f, k, t) as a loop's.
      clip(layerName, timing, draw) {
        const chain = chainHere();
        const at = "g.clip(" + show(layerName) + ")";
        fresh(layerName, at);
        const {every, count} = timed(timing, at);
        return layer(layerName, "clip", every, count, (f, k) => draw(f, k, k * every / GLYPH_TICKS), at, chain, all);
      },

      // A clip that flips one picture of the theme's characters into another (R9), returned as g.clip returns one:
      // from(f) and to(f) each draw a picture with puts alone, and {every 1...4 ticks a frame (2), flips 1...48 (8),
      // stagger 0...2 (0.6), seed (1)} say how. Each place either picture puts a cell in begins at a frame of its own,
      // ⌊share × stagger × flips⌋ with `share` from cozy.hash of its column, row and the seed, and lands `flips`
      // frames later: before that it shows from's cell, from then on to's, so the last frame is `to` cell for cell.
      // Between the two, a place that is a character in either picture goes forward round the wheel (g.chars.wheel)
      // from its character in `from` to its character in `to` (the wheel's first where it is another mark or none),
      // ⌊k × n ÷ flips⌋ of its n steps at its k-th frame, in to's ink, through and ground (from's where to has none).
      // A place whose two cells are equal never changes. The clip has ⌈flips × (1 + stagger)⌉ + 1 frames.
      flap(layerName, timing, from, to) {
        const chain = chainHere();
        const at = "g.flap(" + show(layerName) + ")";
        fresh(layerName, at);
        if (chars === undefined) {
          fail(at, "a flap flips the theme's characters; give the theme's characters as chars in cozy.glyphs");
        }
        fields(timing, ["every", "flips", "stagger", "seed"], at, "the timing");
        const every = timing.every === undefined ? 2 : wholeWithin(timing.every, 1, GLYPH_EVERY, at, "every");
        const flips = timing.flips === undefined ? 8 : wholeWithin(timing.flips, 1, GLYPH_FLIPS, at, "flips");
        const stagger = timing.stagger === undefined ? 0.6 : within(timing.stagger, 0, GLYPH_STAGGER, at, "stagger");
        const seed = timing.seed === undefined ? 1 : whole(timing.seed, at, "the seed");
        if (!Number.isSafeInteger(seed)) fail(at, "the seed is a whole number within ±(2^53 − 1), not " + seed);
        // Each picture's cells by place, drawn as a frame is and held to puts.
        const picture = (draw, word) => {
          if (typeof draw !== "function") throw new TypeError(at + ": " + word + " is a function, not " + show(draw));
          const owner = "flap " + show(layerName) + " " + word;
          const frame = frameOf(owner, {reaches: new Set(), emits: false});
          drawing = owner;
          try {
            draw(frame.api);
          } finally {
            drawing = null;
          }
          for (const cell of frame.cells().values()) {
            if (isShadeCell(cell)) fail(at, word + " draws a shade or a light; a flap's pictures are puts alone");
          }
          return frame.cells();
        };
        const before = picture(from, "from"), after = picture(to, "to");
        // A put's fields, from its 48 bits as packPut lays them.
        const charOf = (cell) => {
          if (cell === undefined) return 0;
          const lo = cell % TWO_32;
          return (lo >>> 17 & 0x1f) === GLYPH_CHAR ? chars.wheel[lo >>> 22 & 0x3f] : 0;
        };
        const isChar = (cell) => cell !== undefined && ((cell % TWO_32) >>> 17 & 0x1f) === GLYPH_CHAR;
        const count = Math.ceil(flips * (1 + stagger)) + 1, wheelSize = chars.api.count;
        const seeded = hash(seed);
        const places = [];
        for (const place of new Set([...before.keys(), ...after.keys()])) {
          const was = before.get(place), will = after.get(place);
          const column = place % denseColumns, row = Math.floor(place / denseColumns);
          const share = hash((hash((seeded + column) >>> 0) + row) >>> 0) / TWO_32;
          const begins = Math.min(Math.floor(share * stagger * flips), count - 1 - flips);
          const start = charOf(was), steps = (charOf(will) - start + wheelSize) % wheelSize;
          // The flipping cell's ink, through and ground: to's, or from's where to has none.
          const lend = will === undefined ? was : will, hi = Math.floor(lend / TWO_32);
          const ink = ((lend % TWO_32) >>> 28) | (hi & 0xff) << 4, through = hi >> 8 & 7, ground = hi >> 11 & 7;
          const flipping = (isChar(was) || isChar(will)) && steps !== 0;
          places.push({place, was, will, begins, start, steps, ink, through, ground, flipping, column, row});
        }
        return layer(layerName, "clip", every, count, (f, k, frame) => {
          for (const p of places) {
            const step = k - p.begins;
            let cell;
            if (step >= flips) cell = p.will;
            else if (step >= 1 && p.flipping) {
              const char = chars.byWheel[(p.start + Math.floor(step * p.steps / flips)) % wheelSize];
              cell = packPut(p.column % GLYPH_TILE_COLUMNS, p.row % GLYPH_TILE_ROWS, GLYPH_CHAR, char, p.ink, p.through,
                p.ground, false, false);
            } else cell = p.was;
            if (cell !== undefined) frame.place(p.place, cell);
          }
        }, at, chain, all);
      },

      // A free layer of one frame: draw(f) lays its marks with f.mark(x, y, {...}).
      freeStill(layerName, draw) {
        const chain = chainHere();
        const at = "g.freeStill(" + show(layerName) + ")";
        fresh(layerName, at);
        return freeLayer(layerName, "still", 1, 1, (f) => draw(f), at, chain, all);
      },

      // A free layer whose frames go round: draw(f, k, t) as a loop's.
      freeLoop(layerName, timing, draw) {
        const chain = chainHere();
        const at = "g.freeLoop(" + show(layerName) + ")";
        fresh(layerName, at);
        const {every, count} = timed(timing, at);
        return freeLayer(
          layerName, "loop", every, count, (f, k) => draw(f, k, k * every / GLYPH_TICKS), at, chain, shownFrames(every, count));
      },

      // A free layer played as a clip is: draw(f, k, t) as a loop's.
      freeClip(layerName, timing, draw) {
        const chain = chainHere();
        const at = "g.freeClip(" + show(layerName) + ")";
        fresh(layerName, at);
        const {every, count} = timed(timing, at);
        return freeLayer(layerName, "clip", every, count, (f, k) => draw(f, k, k * every / GLYPH_TICKS), at, chain, all);
      },

      // The tone grid in the density this run builds, with the canvas's tone: {columns, rows, cell} with the tone cell
      // {width, height} in the theme's points; null without a tone.
      toneGrid,

      // A surface the theme's tone cells are drawn in (R2), at most 32 a theme and only with the canvas's tone:
      // `ramp` 2 to 8 of the theme's inks a tone runs through from 0 to 1; `dither` 0...1 (1), 1 stepping from one ink
      // to the next where the threshold says and 0 blending them; `grain` the threshold's texel in points, 0.5, 1 or 2
      // (1); `threshold` "bayer" or "blue" ("bayer"); `takes` 0...4 (0), how much of the glow's light adds to the tone;
      // `lit` a ramp as long taken where the tone is mostly the glow's (none); `gloss` {strength 0...4, tightness
      // 1...64}, a shine on a cloud's points in tone (none); `emits` {strength over 0 to 4, reach "near" or "wide"}, the
      // surface's cells feeding the glow their tone times the strength in the ramp's ink (none). A frozen handle; two
      // calls that say the same give the same one.
      surface(given) {
        if (drawing !== null) fail("g.surface", "called inside " + drawing + "'s draw; make surfaces before the layers");
        return surfaceMade(given, "g.surface");
      },

      // A tone layer of one frame (R1): draw(f) lays its tone cells with f.tone(column, row, {surface, tone, coverage})
      // in the layer's own steps, f's columns, rows, cell, x, y, column and row those of its lattice. {step, lift} as
      // toneOptions takes them. The handle has when, enter, exit and on.
      toneStill(layerName, options, draw) {
        const chain = chainHere();
        const at = "g.toneStill(" + show(layerName) + ")";
        fresh(layerName, at);
        return toneLayer(layerName, "still", 1, 1, toneOptions(options, at, false), (f) => draw(f), at, chain, all);
      },

      // A tone layer whose frames go round, {seconds, every, step, lift}: draw(f, k, t) as a loop's, f as a tone still's.
      // Its frames draw at most 32000 tone cells each in density 1.
      toneLoop(layerName, options, draw) {
        const chain = chainHere();
        const at = "g.toneLoop(" + show(layerName) + ")";
        fresh(layerName, at);
        const made = toneOptions(options, at, true);
        return toneLayer(layerName, "loop", made.every, made.count, made, (f, k) => draw(f, k, k * made.every / GLYPH_TICKS),
          at, chain, shownFrames(made.every, made.count));
      },

      // A tone layer played as a clip is, {seconds at most 60, every, step, lift}: draw(f, k, t) as a tone loop's.
      toneClip(layerName, options, draw) {
        const chain = chainHere();
        const at = "g.toneClip(" + show(layerName) + ")";
        fresh(layerName, at);
        const made = toneOptions(options, at, true);
        return toneLayer(layerName, "clip", made.every, made.count, made, (f, k) => draw(f, k, k * made.every / GLYPH_TICKS),
          at, chain, all);
      },

      // A tone layer of `n` parts, {step, lift}, of which a count shows the first so many: draw(f, i) draws part i. Each
      // part is a plate of the canvas in tone, and a theme's tone stills and parts take at most 64 MiB of plates in
      // density 1. The handle has a count beside a tone still's.
      toneParts(layerName, n, options, draw) {
        const chain = chainHere();
        const at = "g.toneParts(" + show(layerName) + ")";
        fresh(layerName, at);
        whole(n, at, "the parts");
        if (n < 1) fail(at, "a layer has one part or more, not " + n);
        return toneLayer(layerName, "parts", 1, n, toneOptions(options, at, false), (f, i) => draw(f, i), at, chain, all);
      },

      // A camera for one cloud or several: `eye` and `look` in world units (each within ±512, at least 0.25 apart, the
      // view not within 0.02 of straight up or down), `fov` the degrees over the canvas's height 10...100, `centre`
      // [x, y] in points from the canvas's top-left where `look` lands (the canvas's middle when not given), and one
      // slow `motion` or none, each coming back to where it began and each `period` in seconds, kept to the nearest
      // tick: `{turn: {period, pivot, reverse}}` (30 s or more; `pivot` [x, z], [0, 0] when not given; `reverse` false),
      // `{sway: {degrees, period}}` (over 0 to 8 degrees to each side, 12 s or more) or `{drift: {along, period}}`
      // (12 s or more, `along` [x, y, z] at most a tenth of the distance from eye to look).
      camera(given) {
        const at = "g.camera";
        if (drawing !== null) fail(at, "called inside " + drawing + "'s draw; make cameras before the layers");
        fields(given, ["eye", "look", "fov", "centre", "motion"], at, "a camera");
        const eye = numbersWithin(given.eye, 3, -GLYPH_CLOUD_REACH, GLYPH_CLOUD_REACH, at, "eye");
        const look = numbersWithin(given.look, 3, -GLYPH_CLOUD_REACH, GLYPH_CLOUD_REACH, at, "look");
        const fov = within(given.fov, GLYPH_CLOUD_FOV[0], GLYPH_CLOUD_FOV[1], at, "fov", " degrees");
        const centre = given.centre === undefined
          ? [width / 2, height / 2]
          : [within(list(given.centre, 2, 2, at, "centre")[0], 0, width, at, "centre[0]", " pt"),
             within(given.centre[1], 0, height, at, "centre[1]", " pt")];
        const view = [0, 1, 2].map((k) => look[k] - eye[k]);
        const distance = view.reduce((sum, n) => sum + n * n, 0) ** 0.5;
        if (!(distance >= GLYPH_CLOUD_LOOK)) {
          fail(at, "the eye is " + distance + " from the look, at least " + GLYPH_CLOUD_LOOK + " apart");
        }
        if (!(Math.abs(view[1]) / distance <= GLYPH_CLOUD_STEEP)) {
          fail(at, "the view is steeper than " + GLYPH_CLOUD_STEEP + " of straight down or up; a view straight down has no horizon");
        }
        let motion;
        if (given.motion !== undefined) {
          const here = at + " motion";
          fields(given.motion, ["turn", "sway", "drift"], here, "a motion");
          const kinds = Object.keys(given.motion);
          if (kinds.length !== 1) fail(here, "a camera has one motion, turn, sway or drift, not " + kinds.length);
          const kind = kinds[0], m = given.motion[kind];
          const sub = at + " " + kind;
          if (kind === "turn") {
            fields(m, ["period", "pivot", "reverse"], sub, "a turn");
            motion = {
              kind, ticks: periodTicks(m.period, GLYPH_TURN_TICKS, sub, "the period"),
              pivot: m.pivot === undefined ? [0, 0] : numbersWithin(m.pivot, 2, -GLYPH_CLOUD_REACH, GLYPH_CLOUD_REACH, sub, "the pivot"),
              reverse: m.reverse === undefined ? false : flag(m.reverse, sub, "reverse"),
            };
          } else if (kind === "sway") {
            fields(m, ["degrees", "period"], sub, "a sway");
            const degrees = number(m.degrees, sub, "degrees");
            if (!(degrees > 0 && degrees <= GLYPH_SWAY_DEGREES)) {
              fail(sub, "the degrees are over 0 to " + GLYPH_SWAY_DEGREES + " degrees to each side, not " + degrees);
            }
            motion = {kind, ticks: periodTicks(m.period, GLYPH_SWING_TICKS, sub, "the period"), degrees};
          } else {
            fields(m, ["along", "period"], sub, "a drift");
            const along = numbersWithin(m.along, 3, -Number.MAX_VALUE, Number.MAX_VALUE, sub, "along");
            const length = along.reduce((sum, n) => sum + n * n, 0) ** 0.5;
            if (!(length <= GLYPH_DRIFT_SHARE * distance)) {
              fail(sub, "along goes " + length + ", at most " + GLYPH_DRIFT_SHARE + " of the " + distance
                + " from the eye to what it looks at, " + GLYPH_DRIFT_SHARE * distance);
            }
            motion = {kind, ticks: periodTicks(m.period, GLYPH_SWING_TICKS, sub, "the period"), along};
          }
        }
        // The numbers are the camera's own: frozen here, and copied into each cloud that takes it.
        for (const array of [eye, look, centre, motion && motion.pivot, motion && motion.along]) if (array) Object.freeze(array);
        if (motion) Object.freeze(motion);
        const made = Object.freeze({eye, look, fov, centre, motion});
        cameras.add(made);
        return made;
      },

      // Where `point` [x, y, z] of a cloud seen through `camera` (from g.camera) lands, so that a layer may lay its
      // marks where the cloud's point is drawn: {x, y} in points from this form's canvas's top-left, as `centre` is
      // given, and `depth`, how far along the view it stands in world units. `pose` {turn, tilt, pivot} is the cloud's:
      // the degrees it is turned about the vertical axis and tilted about the x axis (0 when not given), each drawn at
      // its sixteenth of a degree as the engine draws them, and the point it is turned and tilted about ([x, y, z]
      // within ±512, the origin when not given). The camera stands as written: its motion is not played. A point at
      // or behind the eye has a depth of 0 or less and no x or y. A point outside the canvas has its place all the
      // same, though the engine does not draw it; nor does the engine draw a point nearer than a sixteenth of its
      // cloud's `sizeAt`, or between two steps of its cloud's `unit`, which it stands at the nearer of.
      project(camera, point, pose) {
        const at = "g.project";
        if (!cameras.has(camera)) fail(at, "takes a camera made with g.camera, not " + show(camera));
        const p = numbersWithin(point, 3, -Number.MAX_VALUE, Number.MAX_VALUE, at, "the point");
        const given = pose === undefined ? {} : fields(pose, ["turn", "tilt", "pivot"], at, "a pose");
        const turn = given.turn === undefined ? 0 : number(given.turn, at, "turn");
        const tilt = given.tilt === undefined ? 0 : number(given.tilt, at, "tilt");
        const pivot = given.pivot === undefined
          ? [0, 0, 0]
          : numbersWithin(given.pivot, 3, -GLYPH_CLOUD_REACH, GLYPH_CLOUD_REACH, at, "the pivot");
        return projected(camera, p, turn, tilt, pivot);
      },

      // A cloud of points seen through `camera` (from g.camera, given to one cloud or several): draw(c) is called once,
      // here, and lays its points with c.point(x, y, z, {ink, size, light, normal, emit}). `unit` is a step of a
      // point's place in world units (1/4096...1/64, 1/1024 when not given), `fog` [start, length] (the light falls
      // with the distance past start; [0, 1024]), `sizeAt` the distance at which a point has its own size (given),
      // `light` the direction toward the light (none), `ambient` what a point facing away from it keeps (0), `back`
      // what a point facing away from the eye keeps (1), `lit` how much of the glow a point that does not shine
      // takes (0), `chars` the material its points are drawn in when they name none, a handle from g.material or
      // {among, gain, dim, ground} as g.material takes it (none: it is drawn as dots), `pivot` [x, y, z] the point its
      // turn and tilt follows turn it about (its camera's turn's [x, 0, z], else the origin) and `rides` the handle of
      // an earlier cloud it turns with, on the same camera and pivot. The handle has when, emits and follows.
      // A material a cloud in characters and its points are drawn in, {among, gain, dim, ground}: `among` a string of
      // the theme's characters, the darkest first, each once; `gain` 0.01...64 (1) what a point's light is multiplied
      // by before it picks one; `dim` 0...1 (0.4) the ink a dark point keeps; `ground` an ink laid under the written
      // cell, or none. A frozen handle; two calls that say the same give the same one. At most 32 a theme.
      material(given) {
        return materialMade(given, "g.material");
      },

      cloud(layerName, options, draw) {
        const chain = chainHere();
        const at = "g.cloud(" + show(layerName) + ")";
        fresh(layerName, at);
        return cloudLayer(layerName, options, draw, at, chain);
      },

      // A layer of `n` parts, of which a count shows the first so many: draw(f, i) draws part i.
      parts(layerName, n, draw) {
        const chain = chainHere();
        const at = "g.parts(" + show(layerName) + ")";
        fresh(layerName, at);
        whole(n, at, "the parts");
        if (n < 1) fail(at, "a layer has one part or more, not " + n);
        return layer(layerName, "parts", 1, n, (f, i) => draw(f, i), at, chain, all);
      },

      // An event of the theme's own (R23), which a clip may play on and a follow pulse by: one moment in each slot of
      // `every` seconds (30...86 400), at a place in its first half the date and the name settle. Its name is 1 to 40 of
      // a-z, 0-9 and -, none of the engine's words and each once. Gives the name, for .on and a pulse.
      event(eventName, given) {
        const at = "g.event";
        if (drawing !== null) fail(at, "called inside " + drawing + "'s draw");
        glyphName(eventName, at, "an event's name");
        if (GLYPH_ENGINE_WORDS.includes(eventName)) fail(at, "events: " + eventName + " is already a word of the engine's");
        if (events.some((event) => event.name === eventName)) fail(at, "events: " + eventName + " is named twice");
        fields(given, ["every"], at, "an event's timing");
        events.push({name: eventName, every: within(given.every, GLYPH_EVENT_EVERY[0], GLYPH_EVENT_EVERY[1], at, "every", " s")});
        return eventName;
      },

      // The share 0...1 of the sky the theme's scene shows (1 when not given), which thins its meteors (R22), once.
      sky(share) {
        const at = "g.sky";
        if (sky !== null) fail(at, "the sky is given once");
        sky = within(share, 0, 1, at, "the share of the sky the theme sees");
      },

      // What generate returns: the head, and each layer's cells as `bytes`, one buffer a layer in stack order.
      doc() {
        if (drawing !== null) fail("g.doc", "called inside " + drawing + "'s draw");
        const made = Object.assign({}, head, {
          rim: rim === null ? [] : rim.map((stop) => ({elevation: stop.elevation, alpha: stop.alpha})),
          inks: {stops: (stops || []).map((stop, s) => ({
            elevation: stop.elevation, side: stop.side, colours: inks.map((colours) => colours[s]),
          }))},
          stack: [],
        });
        if (glow !== null) made.glow = glow;
        // Written only when given: the theme's own events, and a sky it does not see whole.
        if (events.length > 0) made.events = events.map((event) => ({name: event.name, every: event.every}));
        if (sky !== null && sky !== 1) made.sky = sky;
        if (materials.length > 0) {
          made.materials = materials.map((m) => Object.assign({among: m.among.slice(), gain: m.gain, dim: m.dim},
            m.ground === undefined ? {} : {ground: m.ground}));
        }
        const bytes = [];
        const has = (reach) => glow !== null && glow[reach] !== undefined;
        if (surfaces.length > 0) {
          surfaces.forEach((surface, k) => {
            if (surface.emits !== undefined && !has(surface.emits.reach)) {
              fail("g.surface", "surface " + k + " emits to the glow's " + surface.emits.reach + " reach, which g.glow does not give");
            }
          });
          made.surfaces = surfaces.map((surface) => JSON.parse(JSON.stringify(surface)));
        }
        // The stack's places (R16): an entry of no group takes one, a run of the members of one either group one
        // together. A group whose members stand apart, or with a member without when before its last, is refused.
        const places = [];
        stack.forEach((entry, i) => {
          const group = entry.head.either;
          const last = places[places.length - 1];
          if (group !== undefined && last !== undefined && stack[i - 1].head.either === group) last.push(entry);
          else places.push([entry]);
        });
        const seen = new Set();
        for (const place of places) {
          const group = place[0].head.either;
          if (group === undefined) continue;
          if (seen.has(group)) {
            fail(place[0].owner + ".either", "the members of either group " + show(group) + " stand apart; a group's "
              + "members stand next to each other in the stack");
          }
          seen.add(group);
          place.slice(0, -1).forEach((member) => {
            if (member.head.when === undefined) {
              fail(member.owner + ".either", "a member of either group " + show(group) + " without when stands before "
                + "the group's last; it would always hold and hide the members after it");
            }
          });
        }
        // What only the whole theme settles of its events and follows, as the reader holds it (R23, R24, F4, F14): each
        // layer's on names an event; each follow's target is one its layer has, its line's values lie within the
        // target's, and a pulse is of an event; pick is not beside count, nor a count follow beside the layer's own
        // count; at most GLYPH_MOVED_TONE_LAYERS tone layers move, and no emitting surface is scaled by two layers.
        const noEvent = " is no event: neither one the engine gives nor one of the theme's events";
        const pulsed = (follow, at) => {
          if (isObject(follow.of) && follow.of.pulse !== undefined && !isEvent(follow.of.pulse)) {
            fail(at, "a pulse of " + show(follow.of.pulse) + ", which" + noEvent);
          }
        };
        let moved = 0;
        const scaled = new Map();
        for (const entry of stack) {
          const head = entry.head;
          if (head.field !== undefined) {
            const at = "g." + head.field.split("@")[0] + "(" + show(head.name) + ").follows";
            for (const follow of head.follows || []) if (follow.line !== undefined) pulsed(follow, at);
            continue;
          }
          if (head.on !== undefined && !isEvent(head.on)) fail(entry.owner + ".on", "on " + show(head.on) + noEvent);
          const follows = head.follows || [];
          if (follows.length === 0) continue;
          const at = entry.owner + ".follows";
          const cloud = head.cloud, inTone = cloud !== undefined && cloud.tone === true && cloud.chars !== true;
          const toneLayer = head.tone !== undefined && cloud === undefined && head.free !== true;
          const lift = toneLayer && head.tone.lift === true;
          const emitting = toneLayer && !lift
            ? [...entry.laid].filter((k) => k < surfaces.length && surfaces[k].emits !== undefined).sort((a, b) => a - b)
            : [];
          const frames = head.frames.length;
          const kind = cloud !== undefined
            ? (cloud.chars ? "a cloud in characters" : cloud.tone ? "a cloud in tone" : "a cloud of dots")
            : head.tone !== undefined
              ? (head.tone.lift ? "a lift" : "a tone " + head.kind + " of step " + head.tone.step)
              : "a " + (head.free ? "free " : "") + head.kind + " of " + (head.free ? "marks" : "cells");
          for (const follow of follows) {
            const what = follow.what;
            let has, span = [0, 1];
            switch (what) {
              case "cover": has = toneLayer && !lift; break;
              case "lift": has = lift; break;
              case "emit":
                has = cloud !== undefined
                  ? head.emit !== undefined || (inTone && cloud.front !== undefined && cloud.front.emit !== undefined)
                  : toneLayer ? emitting.length > 0 : head.emit !== undefined;
                span = [0, GLYPH_EMIT];
                break;
              case "light": has = cloud !== undefined && cloud.chars !== true; span = [0, 4]; break;
              case "gloss": has = inTone; span = [0, 4]; break;
              case "front": has = inTone && cloud.front !== undefined; break;
              case "count": has = cloud === undefined && head.kind === "parts"; span = [0, frames]; break;
              case "pick": has = cloud === undefined && head.kind === "parts"; span = [0, Math.max(frames - 1, 0)]; break;
              case "points": has = cloud !== undefined && cloud.chars !== true; break;
              case "column": has = toneLayer && head.tone.step === 1; span = [-columns, columns]; break;
              case "row": has = toneLayer && head.tone.step === 1; span = [-rowCount, rowCount]; break;
              case "turn": case "tilt": case "lightElevation":
                has = cloud !== undefined;
                span = [-Number.MAX_VALUE, Number.MAX_VALUE];
                break;
            }
            if (!has) fail(at, "follows " + what + ", and " + kind + " has none of it");
            follow.line.forEach((point, k) => {
              within(point[1], span[0], span[1], at, "follows " + what + ": the line's point " + k + "'s value");
            });
            pulsed(follow, at);
          }
          const targets = new Set(follows.map((follow) => follow.what));
          if (targets.has("pick") && targets.has("count")) {
            fail(at, "follows both pick and count; parts show one alone or their first so many");
          }
          if (targets.has("count") && head.count !== undefined) {
            fail(at, "follows count, and is already counted by " + head.count);
          }
          if (toneLayer && (targets.has("column") || targets.has("row")) && ++moved > GLYPH_MOVED_TONE_LAYERS) {
            fail(at, "stack: " + moved + " tone layers moved by a follow of column or row, over the "
              + GLYPH_MOVED_TONE_LAYERS + " of the cap on moved tone layers");
          }
          if (toneLayer && targets.has("emit")) {
            for (const surface of emitting) {
              if (scaled.has(surface)) {
                fail(at, "follows emit, and so does " + scaled.get(surface) + ", which lays the same emitting surface "
                  + surface + "; a surface's emission is scaled surface-wide, by one layer");
              }
              scaled.set(surface, entry.owner);
            }
          }
        }
        // What a rider asks of the cloud it rides, which only the whole theme settles: that it is of this theme, follows
        // no tilt and turns, by a follow or by its camera.
        for (const entry of stack) {
          const ridden = entry.ridden;
          if (ridden === undefined) continue;
          const riddenName = show(ridden.head.layer);
          if (!stack.includes(ridden)) fail(entry.at, "rides " + riddenName + ", which is no cloud of this theme");
          const targets = (ridden.head.follows || []).map((follow) => follow.what);
          if (targets.includes("tilt")) {
            fail(entry.at, "rides " + riddenName + ", which follows tilt; a cloud rides one that does not tilt");
          }
          const motion = ridden.head.cloud.motion;
          if (!targets.includes("turn") && !(motion !== undefined && motion.kind === "turn")) {
            fail(entry.at, "rides " + riddenName + ", which does not turn: it has neither a follow of turn nor a turn motion");
          }
        }
        // The theme's clouds against their caps, a place counting its largest member: the points of its clouds of
        // dots, of its clouds gathered (in characters and in tone), and what they cover.
        const sums = {dots: 0, gathered: 0, cover: 0};
        const capOf = {
          dots: [GLYPH_CLOUDS_THEME, (n) => "a theme's clouds of dots hold at most " + GLYPH_CLOUDS_THEME + " points "
            + "together (an either group its largest member), and with this cloud they hold " + n],
          gathered: [GLYPH_CHAR_CLOUDS_THEME, (n) => "a theme's clouds in characters and in tone hold at most "
            + GLYPH_CHAR_CLOUDS_THEME + " points together (an either group its largest member), and with this cloud "
            + "they hold " + n],
          cover: [cloudCap, (n) => "a theme's clouds cover at most " + cloudCap + " pt² at their points' "
            + "own size (a shining point nine times its area, an either group its largest member), and with this cloud "
            + "they cover " + n + " pt²"],
        };
        for (const place of places) {
          for (const key of ["dots", "gathered", "cover"]) {
            let largest = null;
            for (const member of place) {
              if (member.points !== undefined && (largest === null || member.points[key] > largest.points[key])) largest = member;
            }
            if (largest === null) continue;
            sums[key] += largest.points[key];
            if (sums[key] > capOf[key][0]) fail(largest.owner, capOf[key][1](sums[key]));
          }
        }
        for (const entry of stack) {
          const grains = entry.head.field === "particles@1" ? entry.head.params.free : undefined;
          if (grains !== undefined && grains.glow !== undefined && !has(grains.glow.reach)) {
            fail("g.particles(" + show(entry.head.name) + ").free.glow",
              "the glow's " + grains.glow.reach + " reach is not given by g.glow");
          }
          if (entry.feeding !== undefined) {
            for (const reach of entry.feeding.reaches) {
              if (!has(reach)) fail(entry.owner, "a light feeds the glow's " + reach + " reach, which g.glow does not give");
            }
            const emit = entry.head.emit;
            if (entry.feeding.emits && emit === undefined) fail(entry.owner, "a put emits, but the layer has no .emits");
            const front = entry.head.cloud === undefined ? undefined : entry.head.cloud.front;
            if (front !== undefined && front.emit !== undefined && !has(front.emit.reach)) {
              fail(entry.owner + " front", "the glow's " + front.emit.reach + " reach is not given by g.glow");
            }
            if (entry.head.cloud !== undefined) {
              const shining = entry.head.cloud.emitters;
              if (shining > 0 && emit === undefined) fail(entry.owner, "a point shines (emit: true), but the cloud has no .emits");
              if (shining === 0 && emit !== undefined) fail(entry.owner + ".emits", "the cloud has no shining point (emit: true)");
            }
            if (emit !== undefined && !has(emit.reach)) {
              fail(entry.owner + ".emits", "the glow's " + emit.reach + " reach is not given by g.glow");
            }
          }
          const copy = Object.assign({}, entry.head);
          if (entry.bytes !== undefined) {
            copy.block = bytes.length;
            bytes.push(entry.bytes);
          }
          made.stack.push(copy);
        }
        made.bytes = bytes;
        return made;
      },
    };
    return Object.freeze(g);
  }

  // The caps a glyph theme writes against, by the names of GlyphCaps, each the value the reader refuses at.
  const caps = Object.freeze({
    cellsAFrame: GLYPH_FRAME_CELLS, toneCellsAFrame: GLYPH_TONE_FRAME_CELLS, columns: GLYPH_COLUMNS, rows: GLYPH_ROWS,
    particles: GLYPH_PARTICLES, grains: GLYPH_GRAINS, surfaces: GLYPH_SURFACES, materials: GLYPH_MATERIALS,
    chars: GLYPH_CHARS, cloudPoints: GLYPH_CLOUD_POINTS, cloudPointsATheme: GLYPH_CLOUDS_THEME,
    charCloudPoints: GLYPH_CHAR_CLOUDS_THEME, cloudArea: GLYPH_CLOUD_AREA, freeMarkPoints: GLYPH_FREE_POINTS,
  });

  Object.defineProperty(globalThis, "cozy", {
    value: Object.freeze({
      theme, glyphs, screen, hash, rand, manPoint, reach, headings, skiFrame, skiCarryFrame, skiBackFrame, holdFrame,
      leadFrame, text: docText, value, rows: allRows, caps,
    }),
    writable: false, enumerable: false, configurable: false,
  });
})();
