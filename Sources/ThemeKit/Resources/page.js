// The page's script: it collects the picks and notes into one answer to paste, and names the thing one clicks
// in a still. The two functions at the top are pure (no regular expression, nothing of the browser's), so the tests
// run them in the theme tool's sandbox; the wiring at the bottom runs only where there is a document.

// state: {picks: {"<row>": "<option id>"}, notes: {"<row>": "<text>"}, refs: {"<row>": ["<reference>", ...]},
//         free: "<text>", proposed: {"<row>": true}, takeProposals: true|false}
// A pick marked in `proposed` was filled by the proposal; `takeProposals` does the same for every row without a pick.
// Returns the text to paste: a first line "cozydev-page <first 8 of key.page>", then one line of JSON.
function pageAnswer(key, state) {
  const picks = state.picks || {}, notes = state.notes || {}, refs = state.refs || {};
  const rows = [], unanswered = [];
  for (const row of key.rows) {
    let pick = picks[row.row] === undefined || picks[row.row] === "" ? null : picks[row.row];
    let proposed = pick !== null && !!(state.proposed || {})[row.row];
    if (pick === null && state.takeProposals && row.proposal) {
      pick = row.proposal;
      proposed = true;
    }
    if (pick === null) unanswered.push(row.row);
    rows.push({
      row: row.row, moment: row.moment, pick: pick, proposed: proposed,
      note: notes[row.row] || "", refs: refs[row.row] || [],
    });
  }
  const answer = {page: key.page, rows: rows, free: state.free || "", unanswered: unanswered};
  return "cozydev-page " + key.page.slice(0, 8) + "\n" + JSON.stringify(answer);
}

// The text with a reference added at its end, or as it is when the reference already stands in it: clicking the same
// thing again names it once (at stop 1, the tower stood five times in one note).
function pageAdd(text, ref) {
  if (text.indexOf(ref) >= 0) return text;
  return text ? text + " " + ref : ref;
}

// A still's thing's mask is run lengths over its rect, row by row, starting with a run of pixels it left empty.
function pageCovers(thing, x, y) {
  const rx = thing.rect[0], ry = thing.rect[1], rw = thing.rect[2], rh = thing.rect[3];
  if (x < rx || y < ry || x >= rx + rw || y >= ry + rh) return false;
  const at = (y - ry) * rw + (x - rx);
  let seen = 0, drawn = false;
  for (const run of thing.mask) {
    if (at < seen + run) return drawn;
    seen += run;
    drawn = !drawn;
  }
  return false;
}

// A zoom is its region (x, y in scene pixels) magnified by a whole `scale`, with a ruler's band of `inset` pixels at its
// left and top. The scene pixel under a pixel of the picture, or null on the ruler.
function pageZoomPoint(zoom, px, py) {
  if (px < zoom.inset || py < zoom.inset) return null;
  return [zoom.x + Math.floor((px - zoom.inset) / zoom.scale), zoom.y + Math.floor((py - zoom.inset) / zoom.scale)];
}

// The reference of the thing `depth` steps behind the frontmost at a scene pixel, or null: "[contact theme.js:31 item:mug t=480]"
function pageHit(still, x, y, depth) {
  let behind = depth;
  for (const thing of still.things) {
    if (!pageCovers(thing, x, y)) continue;
    if (behind === 0) return "[" + still.theme + " " + thing.ref + " t=" + still.tick + "]";
    behind -= 1;
  }
  return null;
}

// The column a flip shows after `shown`, of `columns`: the next, and the first after the last.
function pageFlip(columns, shown) {
  return columns > 0 ? (shown + 1) % columns : 0;
}

// Where a man's box [x, y, w, h] in a frame's pixels lies over a picture `width` by `height`, as percentages [left, top,
// width, height]; null for a picture of no size.
function pageRing(man, width, height) {
  if (!(width > 0) || !(height > 0)) return null;
  return [100 * man[0] / width, 100 * man[1] / height, 100 * man[2] / width, 100 * man[3] / height];
}

if (typeof document !== "undefined") {
  const read = (id) => JSON.parse(document.getElementById(id).textContent);
  const key = read("answer-key");
  const state = {picks: {}, notes: {}, refs: {}, free: "", proposed: {}, takeProposals: false};
  const box = document.getElementById("answer-text");
  const refresh = () => { box.value = pageAnswer(key, state); };

  for (const radio of document.querySelectorAll("input[data-pick]")) {
    radio.onchange = () => {
      state.picks[radio.dataset.pick] = radio.value;
      delete state.proposed[radio.dataset.pick];
      refresh();
    };
  }
  for (const note of document.querySelectorAll("textarea[data-note]")) {
    note.oninput = () => { state.notes[note.dataset.note] = note.value; refresh(); };
  }
  const free = document.getElementById("answer-free");
  free.oninput = () => { state.free = free.value; refresh(); };
  // The proposals become picks of their own, one for each row without a pick, shown as checked radios.
  document.getElementById("take-proposals").onclick = () => {
    for (const row of key.rows) {
      if (state.picks[row.row] || !row.proposal) continue;
      state.picks[row.row] = row.proposal;
      state.proposed[row.row] = true;
      for (const radio of document.querySelectorAll("input[data-pick]")) {
        if (radio.dataset.pick === String(row.row) && radio.value === row.proposal) radio.checked = true;
      }
    }
    refresh();
  };

  document.getElementById("copy-answer").onclick = () => {
    const select = () => { box.focus(); box.select(); };
    try {
      navigator.clipboard.writeText(box.value).catch(select);
    } catch (refused) {
      select();
    }
  };

  // A selected still flips between its row's columns in place. The stack beside the row holds one picture a column; it
  // carries no source of its own but borrows the grid picture's at load, before any flip can replace it. A selection
  // decodes the stack and the row's masks, and until that is done a key does nothing, so a flip never shows a picture
  // that is not ready.
  let selected = null, ready = false;
  const view = {mask: false, ring: false};
  const copied = ["data-things", "data-man", "data-mask", "data-zoom"];
  const stackOf = (img) => img.closest("section[data-row]").querySelector(".stack");
  const held = [];
  for (const stack of document.querySelectorAll(".stack")) {
    const grid = stack.closest("section[data-row]").querySelectorAll("img[data-flip]");
    for (const own of grid) stack.children[Number(own.dataset.flip)].src = own.src;
  }
  const show = (img, column) => {
    const from = stackOf(img).children[column];
    img.dataset.shown = column;
    img.src = from.src;
    for (const name of copied) {
      if (from.hasAttribute(name)) img.setAttribute(name, from.getAttribute(name)); else img.removeAttribute(name);
    }
    img.title = from.title;
    img.alt = from.alt;
  };
  // The mask and the ring over the selected still, as the shown column has them.
  const overlays = () => {
    if (!selected) return;
    const frame = selected.parentNode;
    const maskImg = frame.querySelector(".maskimg"), ring = frame.querySelector(".ring");
    const mask = selected.dataset.mask;
    if (view.mask && mask) maskImg.src = mask;
    maskImg.hidden = !(view.mask && mask);
    const man = selected.dataset.man;
    const at = man ? pageRing(man.split(",").map(Number), Number(selected.getAttribute("width")), Number(selected.getAttribute("height"))) : null;
    ring.hidden = !(view.ring && at);
    if (!ring.hidden) {
      ring.style.left = at[0] + "%";
      ring.style.top = at[1] + "%";
      ring.style.width = at[2] + "%";
      ring.style.height = at[3] + "%";
    }
  };
  const release = () => {
    if (!selected) return;
    show(selected, Number(selected.dataset.flip));
    view.mask = view.ring = false;
    overlays();
    selected.parentNode.classList.remove("sel");
    selected = null;
    ready = false;
  };
  const select = (img) => {
    if (selected === img) return;
    release();
    selected = img;
    ready = false;
    img.dataset.shown = img.dataset.flip;
    img.parentNode.classList.add("sel");
    const waits = [];
    for (const one of stackOf(img).children) {
      waits.push(one.decode());
      if (one.dataset.mask) {
        const mask = new Image();
        mask.src = one.dataset.mask;
        held.push(mask);
        waits.push(mask.decode());
      }
    }
    const chosen = img;
    Promise.all(waits.map((wait) => wait.catch(() => null))).then(() => { if (selected === chosen) ready = true; });
  };
  document.addEventListener("keydown", (event) => {
    if (event.metaKey || event.ctrlKey || event.altKey) return;
    if (event.target.tagName === "TEXTAREA" || event.target.tagName === "INPUT") return;
    if (event.key === "Escape") { release(); return; }
    if (!selected || !"fdm".includes(event.key)) return;
    event.preventDefault();
    if (!ready) return;
    if (event.key === "f") show(selected, pageFlip(stackOf(selected).children.length, Number(selected.dataset.shown)));
    if (event.key === "d") view.mask = !view.mask;
    if (event.key === "m") view.ring = !view.ring;
    overlays();
  });

  // A click on a still names the thing; a second click on the same pixel names the one behind it. Clips have no
  // things, so they take no clicks.
  let last = null;
  for (const img of document.querySelectorAll("img[data-things]")) {
    if (img.closest(".stack")) continue;
    img.onclick = (event) => {
      if (img.dataset.flip !== undefined) select(img);
      const still = read(img.dataset.things);
      const box = img.getBoundingClientRect();
      const px = Math.floor((event.clientX - box.left) * img.naturalWidth / box.width);
      const py = Math.floor((event.clientY - box.top) * img.naturalHeight / box.height);
      let x = px, y = py;
      if (img.dataset.zoom) {
        const z = img.dataset.zoom.split(",").map(Number);
        const at = pageZoomPoint({x: z[0], y: z[1], scale: z[2], inset: z[3]}, px, py);
        if (at === null) return;
        x = at[0];
        y = at[1];
      }
      const again = last && last.img === img && last.x === x && last.y === y;
      let depth = again ? last.depth + 1 : 0;
      let ref = pageHit(still, x, y, depth);
      if (ref === null && depth > 0) {
        depth = 0;
        ref = pageHit(still, x, y, depth);
      }
      last = {img: img, x: x, y: y, depth: depth};
      if (ref === null) return;
      const section = img.closest("[data-row]");
      if (section) {
        const row = section.dataset.row;
        const note = section.querySelector("textarea[data-note]");
        state.notes[row] = pageAdd(state.notes[row] || "", ref);
        note.value = state.notes[row];
        const refs = (state.refs[row] = state.refs[row] || []);
        if (refs.indexOf(ref) < 0) refs.push(ref);
      } else {
        state.free = pageAdd(state.free || "", ref);
        free.value = state.free;
      }
      refresh();
    };
  }
  refresh();
}
