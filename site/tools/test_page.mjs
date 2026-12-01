// Tests for the site's page logic (site/src/js/stage.js): which clip shows and which clips play.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync, existsSync } from "node:fs";
import { execFileSync } from "node:child_process";
import vm from "node:vm";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";

const here = dirname(fileURLToPath(import.meta.url));

function load(name, extra = {}) {
  const ctx = vm.createContext({ console, ...extra });
  ctx.window = ctx;
  vm.runInContext(readFileSync(join(here, "..", "src", "js", name), "utf8"), ctx, { filename: name });
  return ctx;
}
const STAGE = load("stage.js").STAGE;

// A video element as the loop sees it: it counts its loads and pauses, and its play can be refused, left unanswered
// (pend, until answer()) or made to stand still (stand).
function fakeClip(clock) {
  const c = {
    loads: 0, pauses: 0, refuse: false, pend: false, stand: false,
    paused: true, ended: false, currentTime: 0, preload: "none", poster: "", onended: null,
    _src: "", _waiting: null, _last: 0,
    get src() { return this._src; },
    set src(v) { this._src = v; this.loads += 1; this.currentTime = 0; this.ended = false; this.paused = true; },
    play() {
      if (this.refuse) return Promise.reject(new Error("refused"));
      if (this.pend) return new Promise((res) => { this._waiting = res; });
      this.paused = false; this._last = clock.t;
      return Promise.resolve();
    },
    answer() { this.paused = false; this._last = clock.t; const r = this._waiting; this._waiting = null; if (r) r(); },
    pause() { this.pauses += 1; this.paused = true; },
  };
  return c;
}

function stage() {
  const clock = { t: 0 };
  const timers = [];
  const clips = [fakeClip(clock), fakeClip(clock)];
  const shows = [];
  const highlights = [0, 1, 2].map((i) => ({ src: "h" + i + ".mp4", poster: "h" + i + ".jpg" }));
  const loop = new STAGE.Loop({
    clips, highlights, fade: 1400, stall: 6000,
    now: () => clock.t,
    after: (ms, fn) => { timers.push({ at: clock.t + ms, fn }); },
    show: (i) => { shows.push(i); },
  });
  function advance(dt) {
    clips.forEach((c) => { if (!c.paused && !c.stand && !c.ended) c.currentTime += dt / 1000; });
    clock.t += dt;
  }
  function run(ms) {
    const end = clock.t + ms;
    while (clock.t < end) {
      advance(Math.min(125, end - clock.t));
      for (;;) {
        const due = timers.filter((x) => x.at <= clock.t).sort((a, b) => a.at - b.at)[0];
        if (!due) break;
        timers.splice(timers.indexOf(due), 1);
        due.fn();
      }
      loop.tick();
    }
  }
  const settle = async () => { for (let i = 0; i < 5; i++) await Promise.resolve(); };
  return { loop, clips, shows, highlights, run, settle };
}

test("a switch inside another's fade never pauses the clip that shows", async () => {
  const s = stage();
  s.loop.go(0); await s.settle();
  s.loop.go(1); await s.settle();
  s.loop.go(2); await s.settle();
  const shown = s.loop.shown, before = shown.pauses;
  s.run(2000);
  assert.equal(shown.src, "h2.mp4");
  assert.equal(shown.pauses, before);
  assert.equal(shown.paused, false);
});

test("a leading clip is shown first, the highlight after it is the only one fetched ahead, and the round goes on from there", async () => {
  const s = stage();
  s.loop.lead({ src: "w.mp4", poster: "" }, 1); await s.settle();
  assert.deepEqual(s.shows, [-1]);
  s.run(3000);
  const srcs = s.clips.map((c) => c.src).sort();
  assert.deepEqual(srcs, ["h1.mp4", "w.mp4"]);
  s.loop.shown.ended = true; s.loop.shown.onended(); await s.settle();
  assert.deepEqual(s.shows, [-1, 1]);
  s.loop.shown.ended = true; s.loop.shown.onended(); await s.settle();
  s.loop.shown.ended = true; s.loop.shown.onended(); await s.settle();
  assert.deepEqual(s.shows, [-1, 1, 2, 0]);
});

test("a leading clip is fetched while the loop is held and plays only when the hold ends", async () => {
  const s = stage();
  s.loop.hold(true);
  s.loop.lead({ src: "w.mp4", poster: "" }, 1); await s.settle();
  const lead = s.loop.shown;
  assert.equal(lead.src, "w.mp4");
  assert.equal(lead.preload, "auto");
  assert.equal(lead.paused, true);
  s.run(3000);
  assert.equal(lead.paused, true);
  assert.deepEqual(s.shows, [-1]);
  s.loop.hold(false); await s.settle();
  assert.equal(lead.paused, false);
});

test("a leading clip that is refused its play gives way like any other", async () => {
  const s = stage();
  s.clips.forEach((c) => { c.refuse = true; });
  s.loop.lead({ src: "w.mp4", poster: "" }, 1); await s.settle();
  assert.deepEqual(s.shows, [-1]);
  s.run(7000); await s.settle();
  assert.deepEqual(s.shows, [-1, 1]);
});

test("a choice made while the leading clip shows takes its place at once", async () => {
  const s = stage();
  s.loop.lead({ src: "w.mp4", poster: "" }, 1); await s.settle();
  s.loop.go(2); await s.settle();
  assert.deepEqual(s.shows, [-1, 2]);
  assert.equal(s.loop.shown.src, "h2.mp4");
  assert.equal(s.loop.shown.paused, false);
});

test("a clip refused its play shows its still, the next highlight takes its turn, and a tap starts it", async () => {
  const s = stage();
  s.clips.forEach((c) => { c.refuse = true; });
  s.loop.go(0); await s.settle();
  assert.deepEqual(s.shows, [0]);
  assert.equal(s.loop.shown.poster, "h0.jpg");
  s.run(7000); await s.settle();
  assert.deepEqual(s.shows, [0, 1]);
  s.clips.forEach((c) => { c.refuse = false; });
  s.loop.tap(); await s.settle();
  assert.equal(s.loop.shown.paused, false);
});

test("a clip whose play has not answered is shown at once, fetched once, and gives way like any other", async () => {
  const s = stage();
  s.clips.forEach((c) => { c.pend = true; });
  s.loop.go(0);
  assert.deepEqual(s.shows, [0]);
  const first = s.loop.shown;
  s.run(5000);
  assert.equal(first.loads, 1);
  assert.deepEqual(s.shows, [0]);
  s.run(2000);
  assert.deepEqual(s.shows, [0, 1]);
  first.answer(); await s.settle();
  assert.equal(first.paused, true);
});

test("a clip that stands gives its place to the next, once", async () => {
  const s = stage();
  s.loop.go(0); await s.settle();
  s.loop.shown.stand = true;
  s.run(5000); await s.settle();
  assert.deepEqual(s.shows, [0]);
  s.run(2000); await s.settle();
  assert.deepEqual(s.shows, [0, 1]);
});

test("a clip that ends is followed by the next, and the last by the first", async () => {
  const s = stage();
  s.loop.go(2); await s.settle();
  s.loop.shown.ended = true; s.loop.shown.onended();
  await s.settle();
  assert.deepEqual(s.shows, [2, 0]);
});

test("only the next highlight's clip is fetched while one plays", async () => {
  const s = stage();
  s.loop.go(0); await s.settle();
  s.run(3000);
  assert.deepEqual(s.clips.map((c) => c.src).sort(), ["h0.mp4", "h1.mp4"]);
});

test("nothing plays while the page is held, no turn is taken, and the shown clip plays again after", async () => {
  const s = stage();
  s.loop.go(0); await s.settle();
  s.loop.hold(true); s.run(8000); await s.settle();
  assert.equal(s.clips.every((c) => c.paused), true);
  s.loop.hold(false); s.run(250); await s.settle();
  assert.equal(s.loop.shown.paused, false);
  assert.deepEqual(s.shows, [0]);
});

test("a choice made while the page is held shows its still and plays nothing", async () => {
  const s = stage();
  s.loop.hold(true);
  s.loop.go(1); await s.settle(); s.run(1000);
  assert.deepEqual(s.shows, [1]);
  assert.equal(s.loop.shown.poster, "h1.jpg");
  assert.equal(s.clips.every((c) => c.paused), true);
});

test("of six cards in view four play, one that leaves lets the next start, and the window takes a place", () => {
  const playing = new Set();
  const cards = new STAGE.Cards({ most: 4, play: (k) => playing.add(k), pause: (k) => playing.delete(k) });
  ["a", "b", "c", "d", "e", "f"].forEach((k) => cards.seen(k, true));
  assert.deepEqual([...playing].sort(), ["a", "b", "c", "d"]);
  cards.seen("b", false);
  assert.deepEqual([...playing].sort(), ["a", "c", "d", "e"]);
  cards.room(3);
  assert.deepEqual([...playing].sort(), ["a", "c", "d"]);
  cards.hold(true);
  assert.equal(playing.size, 0);
});

test("on a slow line the first screen fetches only the first clip", async () => {
  const s = stage();
  s.clips.forEach((c) => { c.pend = true; });
  s.loop.go(0);
  s.run(2000); await s.settle();
  assert.deepEqual(s.clips.map((c) => c.src).filter(Boolean), ["h0.mp4"]);
});

test("a first screen shown while the page is held fetches only the first clip", async () => {
  const s = stage();
  s.loop.hold(true);
  s.loop.go(0); await s.settle(); s.run(2000);
  assert.deepEqual(s.clips.map((c) => c.src).filter(Boolean), ["h0.mp4"]);
});

test("while every play is refused each turn fetches the clip it shows and nothing ahead", async () => {
  const s = stage();
  s.clips.forEach((c) => { c.refuse = true; });
  s.loop.go(0); await s.settle();
  s.run(3000); await s.settle();
  assert.deepEqual(s.clips.map((c) => c.src).filter(Boolean), ["h0.mp4"]);
  s.run(57000); await s.settle();
  const loads = s.clips[0].loads + s.clips[1].loads;
  assert.ok(loads <= s.shows.length, loads + " loads for " + s.shows.length + " turns");
  assert.equal(s.clips.filter((c) => c.src === s.loop.shown.src).length, 1);
});

test("a choice of the highlight already shown starts it if it stands paused and loads nothing", async () => {
  const s = stage();
  s.clips.forEach((c) => { c.refuse = true; });
  s.loop.go(0); await s.settle();
  const shown = s.loop.shown, loads = shown.loads;
  s.clips.forEach((c) => { c.refuse = false; });
  s.loop.go(0); await s.settle();
  assert.equal(s.loop.shown, shown);
  assert.equal(shown.loads, loads);
  assert.equal(shown.paused, false);
  assert.deepEqual(s.shows, [0]);
});

test("the clip that left keeps playing while it fades and rests after", async () => {
  const s = stage();
  s.loop.go(0); await s.settle();
  const left = s.loop.shown;
  s.loop.go(1); await s.settle();
  s.run(1300);
  assert.equal(left.paused, false);
  s.run(200);
  assert.equal(left.paused, true);
});

test("a highlight shown again starts from its beginning", async () => {
  const s = stage();
  s.loop.go(0); await s.settle();
  s.run(3000);                       // h0 plays; after its fade the other clip fetches h1 ahead
  s.loop.go(1); await s.settle();    // h1 shows on the clip that fetched it
  s.run(3000);                       // the clip that left is given h2 ahead
  s.loop.go(0); await s.settle();    // h0 again
  assert.equal(s.loop.shown.src, "h0.mp4");
  assert.ok(s.loop.shown.currentTime < 0.2, "shown from " + s.loop.shown.currentTime + " s");
  s.loop.go(1); await s.settle();    // and h1, whose clip still holds it 3 s in after the fade
  assert.equal(s.loop.shown.src, "h1.mp4");
  assert.ok(s.loop.shown.currentTime < 0.2, "shown from " + s.loop.shown.currentTime + " s");
});

test("when the layout turns, the shown highlight plays again from the other crop's file, and nothing of the old crop is kept ahead", async () => {
  const s = stage();
  s.loop.go(0); await s.settle();
  s.run(3000);                       // h0 plays; the other clip has fetched h1 ahead in the wide crop
  s.highlights.forEach((h, i) => { h.src = "p" + i + ".mp4"; h.poster = "p" + i + ".jpg"; });
  s.loop.reload(); await s.settle();
  assert.equal(s.loop.shown.src, "p0.mp4");
  assert.equal(s.loop.shown.paused, false);
  assert.deepEqual(s.shows, [0, 0]);
  s.run(3000);
  assert.ok(s.clips.every((c) => c.src.startsWith("p")), s.clips.map((c) => c.src).join(" "));
});

// The window (highlights.js, main.js).

test("each highlight is a choice in the page's order, and its events fall inside its clip in order, the swarm only to a background tab", () => {
  const HIGHLIGHTS = load("highlights.js").HIGHLIGHTS;
  const page = readFileSync(join(here, "..", "src", "index.html"), "utf8");
  const choices = [...page.match(/<div class="choices"[\s\S]*?<\/div>/)[0].matchAll(/<button type="button"(?! id)[^>]*>([^<]+)<\/button>/g)].map((m) => m[1]);
  assert.deepEqual([...HIGHLIGHTS.map((h) => h.choice)], choices);
  const recipe = JSON.parse(readFileSync(join(here, "..", "clips.json"), "utf8")).clips;
  for (const h of HIGHLIGHTS) {
    const clip = recipe.find((c) => c.name === h.clip && c.kind === "highlight");
    assert.ok(clip, h.clip + " is a highlight in clips.json");
    let last = 0;
    for (const e of h.events) {
      assert.ok(e.t >= last && e.t < clip.to - clip.from, h.clip + ": an event at " + e.t + " s in order and inside the clip");
      last = e.t;
      if (e.swarm) {
        assert.ok(e.swarm.to > 0 && e.swarm.to < h.tabs.length, h.clip + ": the swarm goes to a tab in the background");
      }
    }
  }
});

test("one reason for holding ending never lets go of a hold another still needs", () => {
  const { Holds } = load("main.js").MAIN;
  const told = [];
  const holds = new Holds((s) => told.push({ ...s }));
  holds.set("away", false);
  assert.deepEqual(told.at(-1), { page: false, loop: false });
  holds.set("hidden", true);
  holds.set("paused", true);
  holds.set("hidden", false);
  assert.deepEqual(told.at(-1), { page: true, loop: true }, "still paused");
  holds.set("away", true);
  holds.set("paused", false);
  assert.deepEqual(told.at(-1), { page: false, loop: true }, "the page plays, the window out of view stands");
  holds.set("still", true);
  holds.set("away", false);
  assert.deepEqual(told.at(-1), { page: false, loop: true }, "reduced motion keeps the clips standing");
});

// The page's own main.js on the window's fake DOM, with two fake videos and a timer that stands still.
function mainPage(extra = {}, before = () => {}) {
  const w = windowPage(undefined, extra);
  const clock = { t: 0 };
  const videos = [fakeClip(clock), fakeClip(clock)];
  w.win.querySelectorAll = ((old) => (q) => (q === "video.scene" ? videos : old(q)))(w.win.querySelectorAll);
  w.win.addEventListener = () => {};
  w.win.getAttribute = () => null;
  videos.forEach((v) => { v.classList = fakeEl().classList; });
  const pause = fakeEl();
  pause.querySelector = () => fakeEl();
  pause.addEventListener = () => {};
  const doc = w.ctx.document;
  const getById = doc.getElementById;
  doc.getElementById = (id) => (id === "pause" ? pause : getById(id));
  doc.documentElement = fakeEl();
  doc.addEventListener = () => {};
  doc.hidden = false;
  const qsa = doc.querySelectorAll;
  doc.querySelectorAll = (q) => (q === "#choices button:not(#pause)" ? [] : qsa(q));
  Object.assign(w.ctx, { location: { search: "" }, performance: { now: () => clock.t }, setInterval: () => 1, clearInterval() {} });
  before(w.ctx);
  for (const f of ["stage.js", "main.js"]) vm.runInContext(readFileSync(join(here, "..", "src", "js", f), "utf8"), w.ctx, { filename: f });
  return { ...w, videos, MAIN: w.ctx.MAIN };
}

test("the opening's hold ending never lets go of a hold another reason still needs", async () => {
  const { Holds } = load("main.js").MAIN;
  const told = [];
  const holds = new Holds((s) => told.push({ ...s }));
  holds.set("away", false);
  holds.set("opening", true);
  assert.deepEqual(told.at(-1), { page: false, loop: true }, "the opening holds the loop, not the page");
  holds.set("paused", true);
  holds.set("opening", false);
  assert.deepEqual(told.at(-1), { page: true, loop: true }, "still paused");
  holds.set("paused", false);
  assert.deepEqual(told.at(-1), { page: false, loop: false });
});

test("the page's welcome clip stands ready on its first frame while the opening holds, and plays when it lets go", async () => {
  const m = mainPage();
  const clip = m.MAIN.lead();
  await Promise.resolve();
  assert.equal(clip.src, "w.mp4");
  assert.equal(clip.paused, true, "nothing plays while the opening holds");
  assert.equal(clip.currentTime, 0);
  assert.equal(m.ctx.WINDOW.shown, -1, "the window shows the welcome");
  m.MAIN.go();
  await Promise.resolve();
  assert.equal(clip.paused, false);
  clip.ended = true; clip.onended(); await Promise.resolve();
  assert.equal(m.ctx.WINDOW.shown, 0, "after the welcome the round begins with the first of the choices");
});

// The page with html.opening, as the head leaves it for the opening: a watch, and an opening that takes the hooks.
function openingPage() {
  let hooks = null, watch = null;
  const m = mainPage({}, (ctx) => {
    ctx.document.documentElement.classList.add("opening");
    const gate = load("gate.js").GATE;
    watch = gate.watch({ root: ctx.document.documentElement, now: () => 0, hidden: () => false, limit: 4000 });
    ctx.GATE = { watching: watch };
    ctx.OPENING = { begin: (h) => { hooks = h; return true; } };
  });
  return { ...m, hooks: () => hooks, watch };
}

test("under the opening the welcome stands ready with no greeting and nothing else fetched, and plays and greets when the opening says", async () => {
  const m = openingPage();
  await Promise.resolve();
  assert.ok(m.hooks(), "the page lays the opening");
  const clip = m.hooks().clip();
  assert.equal(clip.src, "w.mp4");
  assert.equal(clip.paused, true);
  assert.deepEqual(m.videos.map((v) => v.src).filter(Boolean), ["w.mp4"], "no highlight is fetched under the terminal");
  assert.equal(m.greeting().children.length, 0, "no greeting before the door");
  m.hooks().onClip();
  await Promise.resolve();
  assert.equal(clip.paused, false, "the welcome plays");
  m.hooks().onText(false);
  assert.deepEqual(m.greeting().children.map((l) => l.textContent), [...m.ctx.WELCOME.greeting]);
});

test("when the watch gives the page, it is the page without an opening", async () => {
  const m = openingPage();
  await Promise.resolve();
  m.watch.give();
  await Promise.resolve();
  assert.equal(m.ctx.WINDOW.shown, 0, "the first highlight shows");
  assert.equal(m.greeting().children.length, 2, "the greeting stands");
  assert.equal(m.ctx.document.documentElement.classList.contains("opening"), false);
  assert.equal(m.videos.some((v) => v.src === "another-tab.mp4" && !v.paused), true, "and plays");
});

test("a page whose opening cannot be laid gives the page at once", async () => {
  const m = mainPage({}, (ctx) => {
    ctx.document.documentElement.classList.add("opening");
    ctx.GATE = { watching: load("gate.js").GATE.watch({ root: ctx.document.documentElement, now: () => 0, hidden: () => false, limit: 4000 }) };
    ctx.OPENING = { begin: () => false };
  });
  await Promise.resolve();
  assert.equal(m.ctx.document.documentElement.classList.contains("opening"), false);
  assert.equal(m.ctx.WINDOW.shown, 0);
});

test("a phone's welcome is its standing film, and a turn of the layout while it shows plays the other film", async () => {
  const mq = { matches: true, fns: [], addEventListener(_, f) { this.fns.push(f); } };
  const m = mainPage({ matchMedia: (q) => (/reduced/.test(q) ? { matches: false } : mq) });
  const first = m.MAIN.lead();
  assert.equal(first.src, "wp.mp4");
  mq.matches = false; mq.fns.forEach((f) => f()); await Promise.resolve();
  assert.equal(m.videos.some((v) => v.src === "w.mp4"), true, "the wide film is given after the turn");
  assert.equal(m.ctx.WINDOW.shown, -1);
});

test("an iPad that calls itself a Mac is handed the link, and a Mac is offered the download", () => {
  const { HANDOFF } = load("handoff.js");
  const mac = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15";
  const iphone = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1";
  assert.equal(HANDOFF.handheld(mac, 0), false);
  assert.equal(HANDOFF.handheld(mac, 5), true);
  assert.equal(HANDOFF.handheld(iphone, 5), true);
  assert.equal(HANDOFF.handheld("Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 Chrome/130.0 Mobile Safari/537.36", 5), true);
  assert.equal(HANDOFF.handheld("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/130.0 Safari/537.36", 10), false);
});

test("without a share sheet the link is copied, and without a clipboard it is shown", () => {
  const { HANDOFF } = load("handoff.js");
  assert.equal(HANDOFF.way({ share() {}, clipboard: { writeText() {} } }), "share");
  assert.equal(HANDOFF.way({ clipboard: { writeText() {} } }), "copy");
  assert.equal(HANDOFF.way({}), "show");
});

// A button and a navigator as the hand-over sees them: the click, what is written in its places, and whether the
// click went on to follow the link.
function handover(nav, attrs = {}) {
  const made = [];
  const spans = { label: { textContent: "Download for macOS" } };
  const place = { insertBefore(e) { made.push(e); } };
  const el = () => ({ className: "", textContent: "", setAttribute() {} });
  let click = null;
  const other = {};
  const spaceEv = { followed: true, preventDefault() { this.followed = false; } };
  const button = {
    ownerDocument: { createElement: el }, parentNode: place, nextSibling: null,
    querySelector: (q) => (q === "span" ? spans.label : { setAttribute() {} }),
    setAttribute() {}, getAttribute: (k) => (k in attrs ? attrs[k] : null), classList: { add() {} },
    addEventListener(type, fn) { if (type === "click") click = fn; else other[type] = fn; },
    click() { click(spaceEv); },
  };
  // The note's timer is not run: a test that waited for it would stand for 2.6 s.
  const { HANDOFF } = load("handoff.js", { setTimeout: () => 0, clearTimeout() {} });
  HANDOFF.bind([button], nav);
  const ev = { followed: true, preventDefault() { this.followed = false; } };
  const shown = () => made.find((e) => e.className === "link-shown").textContent;
  const space = () => { const k = { key: " ", prevented: false, preventDefault() { this.prevented = true; } }; other.keydown(k); return new Promise((r) => setTimeout(() => r(k), 0)); };
  return { ev, press: () => { click(ev); return new Promise((r) => setTimeout(r, 0)); }, space, shown, label: () => spans.label.textContent };
}

test("the bar's small hand-over says its own shorter words, and the big one the whole sentence", async () => {
  const small = handover({ clipboard: { writeText() { return Promise.resolve(); } } }, { "data-words": "Send to your Mac" });
  assert.equal(small.label(), "Send to your Mac");
  assert.equal(handover({}).label(), "Send the link to your Mac");
});

test("Space presses the hand-over as it presses a button, and does not scroll the page", async () => {
  const h = handover({});
  const k = await h.space();
  assert.equal(k.prevented, true);
  assert.equal(h.shown(), "https://cozydev.io");
});

test("on a handheld the click does not follow the download link", async () => {
  const h = handover({ share() { return Promise.resolve(); } });
  await h.press();
  assert.equal(h.ev.followed, false);
});

test("a share the person closes shows nothing more, and one that fails or throws shows the address", async () => {
  const abort = handover({ share() { return Promise.reject(Object.assign(new Error("x"), { name: "AbortError" })); } });
  await abort.press();
  assert.equal(abort.shown(), "");
  const failed = handover({ share() { return Promise.reject(new Error("no")); } });
  await failed.press();
  assert.equal(failed.shown(), "https://cozydev.io");
  const thrown = handover({ share() { throw new TypeError("not allowed here"); } });
  await thrown.press();
  assert.equal(thrown.shown(), "https://cozydev.io");
});

test("a clipboard that refuses shows the address, and one that takes the link says so", async () => {
  const refuses = handover({ clipboard: { writeText() { return Promise.reject(new Error("no")); } } });
  await refuses.press();
  assert.equal(refuses.shown(), "https://cozydev.io");
  const takes = handover({ clipboard: { writeText() { return Promise.resolve(); } } });
  await takes.press();
  assert.equal(takes.shown(), "");
  assert.equal(takes.label(), "Link copied");
});

// The window over a film that covers the view (view.js, window.js).

const VIEW = load("view.js").VIEW;

test("a film covers a view of any shape, and its lower right corner stays in the view's", () => {
  for (const view of [{ w: 1440, h: 810 }, { w: 1000, h: 900 }, { w: 2560, h: 1080 }, { w: 400, h: 780 }]) {
    const c = VIEW.cover({ w: 1440, h: 810 }, view);
    assert.deepEqual(Array.from(VIEW.point([1440, 810], c), Math.round), [view.w, view.h]);
    assert.ok(1440 * c.k >= view.w - 1e-9 && 810 * c.k >= view.h - 1e-9);
  }
});

test("his size follows the view's shorter side between a floor and a ceiling", () => {
  const size = (w, h) => VIEW.pixel({ w, h });
  assert.equal(size(1600, 700), size(900, 700), "the same shorter side, the same size");
  assert.ok(size(1200, 600) < size(1200, 700) && size(1200, 700) < size(1200, 800), "grows with it in between");
  assert.equal(size(300, 500), size(400, 780), "smaller than a phone gives the phone's size");
  assert.equal(size(2560, 1440), size(3840, 2160), "larger than a wide screen gives the wide screen's");
  assert.ok(size(400, 780) < size(1440, 810) && size(1440, 810) < size(2560, 1440));
});

// The window with a DOM as small as its mount needs: elements that keep their children, a class list, a style that
// remembers what it was given, and an animation that keeps its keyframes.
function fakeEl(cls = "") {
  const e = {
    className: cls, children: [], style: { props: {}, setProperty(k, v) { this.props[k] = v; } }, dataset: {}, attrs: {},
    offsetLeft: 0, offsetTop: 0, offsetWidth: 0, offsetHeight: 0, clientWidth: 0, clientHeight: 0, animations: [],
    classList: { has: new Set(), add(c) { this.has.add(c); }, remove(c) { this.has.delete(c); }, toggle(c, on) { on ? this.has.add(c) : this.has.delete(c); }, contains(c) { return this.has.has(c); } },
    setAttribute(k, v) { this.attrs[k] = v; },
    append(...n) { this.children.push(...n); },
    replaceChildren(...n) { this.children = n; },
    insertBefore(n, ref) { const k = this.children.indexOf(ref); this.children.splice(k < 0 ? this.children.length : k, 0, n); },
    remove() {},
    get firstChild() { return this.children[0] || null; },
    get textContent() { return this._t != null ? this._t : this.children.map((c) => c.textContent).join(""); },
    set textContent(v) { this._t = v; this.children = []; },
    animate(frames) {
      const a = { frames, cancel() {}, pause() {}, play() {} };
      this.animations.push(a);
      return a;
    },
  };
  return e;
}
function windowPage(size = { w: 1440, h: 810 }, extra = {}) {
  const win = fakeEl("window"), text = fakeEl(), tabrow = fakeEl("tabrow"), caption = fakeEl();
  Object.assign(win, { clientWidth: size.w, clientHeight: size.h });
  Object.assign(text, { offsetLeft: 18, offsetWidth: 560 });
  const tabs = [0, 1, 2].map((n) => {
    const t = fakeEl("tab"), dot = fakeEl("dot");
    Object.assign(t, { offsetLeft: 84 + n * 234, offsetWidth: 230, offsetHeight: 26, offsetTop: 0 });
    t.append(dot);
    t.querySelector = () => dot;
    return t;
  });
  const choices = [0, 1, 2, 3, 4, 5].map(() => { const b = fakeEl(); b.attrs["aria-pressed"] = "false"; return b; });
  const els = { window: win, text, caption };
  const fakeDoc = {
    getElementById: (id) => els[id] || null, createElement: () => fakeEl(),
    querySelectorAll: () => choices,
  };
  win.querySelector = (q) => (q === ".tabrow" ? tabrow : q === ".still img" ? fakeEl() : null);
  win.querySelectorAll = (q) => (q === ".tabrow .tab" ? tabs : []);
  win.insertBefore = (n, ref) => { fakeEl().insertBefore.call(win, n, ref); if (n.className === "greeting") els.greeting = n; };
  const ctx = vm.createContext({ console, document: fakeDoc, addEventListener() {}, setTimeout, clearTimeout, ...extra });
  ctx.window = ctx;
  for (const f of ["view.js", "highlights.js", "window.js"]) vm.runInContext(readFileSync(join(here, "..", "src", "js", f), "utf8"), ctx, { filename: f });
  ctx.CLIPS = { welcome: { src: "w.mp4", poster: "w.jpg", phone: { src: "wp.mp4", poster: "wp.jpg" } } };
  ["another-tab", "the-context", "a-question", "his-own-day", "a-question-at-night", "commits"].forEach((n) => { ctx.CLIPS[n] = { src: n + ".mp4", poster: n + ".jpg" }; });
  assert.equal(ctx.WINDOW.mount(), true);
  return { ctx, win, text, caption, tabs, choices, greeting: () => els.greeting };
}

test("each highlight's sentence is its comment line, and its swarm leaves from a point inside its film", () => {
  const w = windowPage();
  const { HIGHLIGHTS } = w.ctx;
  HIGHLIGHTS.forEach((h, i) => {
    w.ctx.WINDOW.show(i, null);
    const first = w.text.children[0];
    assert.match(first.className, /\bnote\b/);
    assert.equal(first.textContent, "# " + h.caption, h.clip + ": the sentence is the first line");
    // Nothing is written under the window any more, and a turn of the loop's own says nothing to a reader.
    assert.equal(w.caption.textContent, "", h.clip + ": nothing is said for the loop's own turn");
    for (const e of h.events) {
      if (!e.swarm) continue;
      assert.ok(e.swarm.from[0] >= 0 && e.swarm.from[0] < 1440 && e.swarm.from[1] >= 0 && e.swarm.from[1] < 810);
      assert.ok(e.swarm.fromPhone, h.clip + " leaves from a point in the standing film too");
      assert.ok(e.swarm.fromPhone[0] >= 0 && e.swarm.fromPhone[0] < 400 && e.swarm.fromPhone[1] >= 0 && e.swarm.fromPhone[1] < 780);
    }
  });
});

test("the swarm leaves from where the view's shape puts his cap in the film", () => {
  const start = (size) => {
    const w = windowPage(size);
    const clip = { currentTime: 0 };
    w.ctx.WINDOW.show(0, clip);
    clip.currentTime = 2.31;
    w.ctx.WINDOW.tick();
    const fly = w.win.children.find((c) => c.className === "flies").children[0];
    const [x, y] = fly.animations[0].frames[0].transform.match(/-?[\d.]+/g).map(Number);
    const from = w.ctx.HIGHLIGHTS[0].events.find((e) => e.swarm).swarm.from;
    const hat = w.ctx.VIEW.point(from, w.ctx.VIEW.cover({ w: 1440, h: 810 }, size));
    return { x, y, hat };
  };
  const wide = start({ w: 1440, h: 810 }), tall = start({ w: 1000, h: 900 });
  assert.ok(Math.hypot(wide.x - wide.hat[0], wide.y - wide.hat[1]) < 40, "wide view");
  assert.ok(Math.hypot(tall.x - tall.hat[0], tall.y - tall.hat[1]) < 40, "tall view");
  assert.ok(Math.hypot(wide.hat[0] - tall.hat[0], wide.hat[1] - tall.hat[1]) > 60, "the two views put it in different places");
});

test("the welcome shows the greeting alone and presses no choice", () => {
  const w = windowPage();
  w.ctx.WINDOW.show(2, null);
  assert.equal(w.choices[2].attrs["aria-pressed"], "true");
  w.ctx.WINDOW.show(-1, null);
  assert.equal(w.text.children.length, 0, "no line of the terminal's text");
  assert.deepEqual(w.greeting().children.map((l) => l.textContent), [...w.ctx.WELCOME.greeting]);
  assert.ok(w.choices.every((b) => b.attrs["aria-pressed"] === "false"));
  assert.ok(w.tabs.every((t) => t.children.at(-1).dataset.state === "work"), "every tab works");
});

// A line of the first sheet's message on the shown clip's sky (window.js, check.py).

const LISTING = join(here, "..", "..", "build", "site", "media", "clips.js");
test("a line that would not hold 4.5 : 1 on the shown clip's sky stands on a band, and one that holds stands free",
  { skip: !existsSync(LISTING) && "no clips.js: run clips.py first" }, () => {
  const text = readFileSync(LISTING, "utf8");
  const clips = JSON.parse(text.slice(text.indexOf("{"), text.lastIndexOf("}") + 1));
  const day = clips["another-tab"].sky, night = clips["a-question-at-night"].sky;   // Sea Railway by day, Lagoon at night
  const { WINDOW } = windowPage().ctx;
  // check.py judges the greeting and its comment line at the stops of the film they can lie on; the window judges the
  // same span of the same skies, and both say the same.
  const code = [
    "import json, sys", "sys.path.insert(0, sys.argv[1])", "import check",
    "skies = json.loads(sys.argv[2])",
    "role = next(r for r in check.ROLES if r['on'] == 'band')",
    "print(json.dumps({'stops': role['stops'], 'said': {n: check.banded('#ffffff', s, role['stops']) for n, s in skies.items()}}))",
  ].join("\n");
  const { stops, said } = JSON.parse(execFileSync("python3", ["-I", "-c", code, here, JSON.stringify({ day, night })], { encoding: "utf8" }));
  const from = Math.min(...stops) / 4, to = Math.max(...stops) / 4;
  assert.equal(WINDOW.banded(day, from, to), true, "white on Sea Railway's light sky needs its band");
  assert.equal(WINDOW.banded(night, from, to), false, "white on Lagoon's night sky stands free");
  assert.deepEqual(said, { day: WINDOW.banded(day, from, to), night: WINDOW.banded(night, from, to) });
});

test("a wide, short view judges the band on the share of the film it shows, not on the view's own shares", () => {
  // A sky white at its top stop and black from the next on: the greeting's rows lie in the film's top tenth in a view
  // of the film's own shape, and a quarter of the way down it in a view so wide that the film's top is cut away.
  const banded = (size) => {
    const w = windowPage(size);
    Object.assign(w.greeting(), { offsetTop: 62, offsetHeight: 40 });
    Object.assign(w.text, { offsetTop: 122 });
    w.ctx.CLIPS["another-tab"].sky = ["#ffffff", "#000000", "#000000", "#000000", "#000000"];
    w.ctx.WINDOW.show(0, null);
    return w.win.classList.has.has("banded");
  };
  assert.equal(banded({ w: 1440, h: 810 }), true, "in the film's own shape the rows stand on the white top");
  assert.equal(banded({ w: 1920, h: 800 }), false, "in a wide, short view they stand on the dark sky the view shows");
});

// The sheet's turn (sheet.js) against turn.py's, through the vectors file both sides are held to.

const SHEET = (() => {
  const ctx = load("view.js");
  vm.runInContext(readFileSync(join(here, "..", "src", "js", "sheet.js"), "utf8"), ctx, { filename: "sheet.js" });
  return ctx.SHEET;
})();
const VECTORS = JSON.parse(readFileSync(join(here, "sheet-vectors.json"), "utf8"));

// The opening: the gate (gate.js) that says who gets it and gives the page back when it does not start, and the
// opening itself (opening.js), run on stand-ins for the sheet, his film, the welcome clip and the clock.

const GATE = load("gate.js").GATE;
const OPENING = (() => {
  const ctx = load("view.js");
  for (const f of ["sheet.js", "gate.js", "opening.js"]) vm.runInContext(readFileSync(join(here, "..", "src", "js", f), "utf8"), ctx, { filename: f });
  return ctx.OPENING;
})();
// The opening's numbers as the page has them (opening-data.js, the man's real film among them).
const OPENING_DATA = (() => {
  const ctx = vm.createContext({});
  ctx.window = ctx;
  vm.runInContext(readFileSync(join(here, "..", "src", "js", "opening-data.js"), "utf8"), ctx, { filename: "opening-data.js" });
  return JSON.parse(JSON.stringify(ctx.OPENING_DATA));
})();
// The welcome clip's door, in its own seconds: CLIPS.welcome.marks.door from the page's clips.js where it has been
// made, and else as clips.py maps the recipe's door through its sway when it writes that file.
const DOOR = (() => {
  if (existsSync(LISTING)) {
    const text = readFileSync(LISTING, "utf8");
    return JSON.parse(text.slice(text.indexOf("{"), text.lastIndexOf("}") + 1)).welcome.marks.door;
  }
  const code = ["import json, sys", "sys.path.insert(0, sys.argv[1])", "import clips",
    "e = next(c for c in json.load(open(sys.argv[2]))['clips'] if c['name'] == 'welcome')",
    "print(clips.mapped(e['marks']['door'], clips.FPS, e.get('sway')))"].join("\n");
  return +execFileSync("python3", ["-I", "-c", code, here, join(here, "..", "clips.json")], { encoding: "utf8" });
})();
const FIRST_VISIT = { query: null, reduced: false, seen: false, hash: false, nav: "navigate", webgl: true, frames: true, film: true };

test("the opening never plays under reduced motion, without WebGL or without video frame callbacks, whatever the address says", () => {
  assert.equal(GATE.wants(FIRST_VISIT), true, "a first visit that can show it gets it");
  for (const query of [null, "1"]) {
    assert.equal(GATE.wants({ ...FIRST_VISIT, query, reduced: true }), false, "reduced motion, ?opening=" + query);
    assert.equal(GATE.wants({ ...FIRST_VISIT, query, webgl: false }), false, "no WebGL, ?opening=" + query);
    assert.equal(GATE.wants({ ...FIRST_VISIT, query, frames: false }), false, "no video frame callbacks, ?opening=" + query);
  }
});

test("a page without the man's film gets the page at once", () => {
  assert.equal(GATE.wants({ ...FIRST_VISIT, film: false }), false);
  assert.equal(GATE.wants({ ...FIRST_VISIT, film: false, query: "1" }), false, "not even when asked for");
});

test("a returning visitor, a reload, a step back and a link to a place below the first sheet get the page at once", () => {
  assert.equal(GATE.wants({ ...FIRST_VISIT, seen: true }), false, "seen before");
  assert.equal(GATE.wants({ ...FIRST_VISIT, nav: "reload" }), false, "a reload");
  assert.equal(GATE.wants({ ...FIRST_VISIT, nav: "back_forward" }), false, "a step back");
  assert.equal(GATE.wants({ ...FIRST_VISIT, hash: true }), false, "a link to #how");
});

test("?opening=1 plays it for a returning visitor and ?opening=0 keeps it from a new one", () => {
  assert.equal(GATE.wants({ ...FIRST_VISIT, seen: true, nav: "reload", query: "1" }), true);
  assert.equal(GATE.wants({ ...FIRST_VISIT, query: "0" }), false);
});

test("a page asked for one of its stills never gets the opening, even with ?opening=1", () => {
  assert.equal(GATE.query("?show=2&opening=1"), "0");
  assert.equal(GATE.query("?opening=1&show=-1"), "0");
  assert.equal(GATE.query("?opening=1"), "1");
  assert.equal(GATE.query("?opening=0"), "0");
  assert.equal(GATE.query("?seam=edge"), null);
});

test("storage that throws is a first visit, and marking it does not throw", () => {
  const throwing = { getItem() { throw new Error("SecurityError"); }, setItem() { throw new Error("QuotaExceededError"); } };
  assert.equal(GATE.seen(throwing), false);
  assert.doesNotThrow(() => GATE.mark(throwing));
  assert.equal(GATE.wants({ ...FIRST_VISIT, seen: GATE.seen(throwing) }), true);
  const ctx = vm.createContext({});
  ctx.window = ctx;
  Object.defineProperty(ctx, "localStorage", { get() { throw new Error("SecurityError"); } });
  vm.runInContext(readFileSync(join(here, "..", "src", "js", "gate.js"), "utf8"), ctx);
  assert.equal(ctx.GATE.store(), null, "asking for the storage itself throws");
  assert.equal(GATE.seen(ctx.GATE.store()), false);
  assert.doesNotThrow(() => GATE.mark(ctx.GATE.store()));
  const kept = new Map(), storage = { getItem: (k) => kept.get(k) ?? null, setItem: (k, v) => kept.set(k, String(v)) };
  GATE.mark(storage);
  assert.equal(GATE.seen(storage), true, "a storage that works keeps it");
});

// A watch on a clock of its own: tick it every 100 ms while the clock runs.
function watchOn(clock, page) {
  const root = fakeEl();
  root.classList.add("opening");
  const given = [];
  const watch = GATE.watch({ root, now: () => clock.t, hidden: () => page.hidden, limit: 4000 });
  watch.given(() => given.push(clock.t));
  const pass = (ms) => { for (let n = 0; n < ms / 100; n++) { clock.t += 100; watch.tick(); } };
  return { root, watch, given, pass };
}

test("an opening that has not started when the watch runs out gives the page, and time hidden is not counted", () => {
  const clock = { t: 0 }, page = { hidden: false };
  const w = watchOn(clock, page);
  w.pass(2000);
  page.hidden = true;
  w.pass(30000);
  page.hidden = false;
  w.pass(1500);
  assert.equal(w.root.classList.has.has("opening"), true, "three and a half seconds shown, thirty hidden");
  w.pass(1000);
  assert.equal(w.root.classList.has.has("opening"), false, "four seconds shown");
  assert.equal(w.given.length, 1);
  w.pass(5000);
  assert.equal(w.given.length, 1, "once");
  assert.equal(w.watch.started(), false, "an opening ready after that does not begin");
  const late = watchOn({ t: 0 }, { hidden: false });
  late.watch.started();
  late.pass(10000);
  assert.equal(late.root.classList.has.has("opening"), true, "an opening that began is not given up on");
});

// The opening run on stand-ins. A film that plays on the clock and gives its frames; the welcome clip; the sheet that
// counts what it is asked; the watch on the same clock.
function openingRun({ view = [1440, 810], film: filmIs = {}, clip: clipIs = {}, sheet: sheetIs = {}, hidden = false, clipRate = 1 } = {}) {
  const clock = { t: 0 }, timers = [], page = { hidden };
  const w = watchOn(clock, page);
  const fps = OPENING_DATA.fps, duration = OPENING_DATA.film.frames / fps;
  const film = {
    readyState: 4, ended: false, paused: true, currentTime: 0, _src: "img/opening-man.mp4", refuse: false, stand: false, waiting: [], plays: 0,
    get src() { return this._src; },
    removeAttribute(k) { if (k === "src") this._src = ""; },
    load() {},
    play() {
      this.plays += 1;
      if (this.refuse || !this._src) return Promise.reject(new Error("refused"));
      this.paused = false;
      return Promise.resolve();
    },
    pause() { this.paused = true; },
    // A browser's frame callbacks, each with its handle; Safari works for one still asked for while the page stays.
    _asks: 0,
    requestVideoFrameCallback(fn) { fn.ask = ++this._asks; this.waiting.push(fn); return fn.ask; },
    cancelVideoFrameCallback(ask) { this.waiting = this.waiting.filter((fn) => fn.ask !== ask); },
    ...filmIs,
  };
  const clip = { readyState: 4, currentTime: 0, ...clipIs };
  const kept = new Map(), storage = { getItem: (k) => kept.get(k) ?? null, setItem: (k, v) => kept.set(k, String(v)) };
  const seen = { draws: [], sizes: [], removed: 0, boxes: [], clip: 0, text: [], done: [], shown: 0, frames: [], paints: 0 };
  let lost = null;
  const sheet = {
    size(v) { seen.sizes.push([v[0], v[1]]); },
    face() {},
    film(f, b) { seen.boxes.push(f ? b : null); },
    draw(c) { seen.draws.push({ at: clock.t, t: r.at(), c }); },
    lost(fn) { lost = fn; },
    remove() { seen.removed += 1; },
    ...sheetIs,
  };
  const cover = { removed: 0, remove() { this.removed += 1; } };
  const r = OPENING.run({
    view, dpr: 2, data: OPENING_DATA, door: DOOR, sheet, film, clip,
    now: () => clock.t, after: (ms, fn) => timers.push({ at: clock.t + ms, fn }),
    watch: w.watch, font: Promise.resolve(), when: 0, face: () => { seen.paints += 1; return {}; }, root: w.root, cover,
    onShow: () => { seen.shown += 1; GATE.mark(storage); },
    frame: (st) => seen.frames.push(st),
    onClip: () => { seen.clip += 1; },
    onText: (typed) => { seen.text.push({ typed, at: clock.t, clip: clip.currentTime }); },
    onDone: (how) => { seen.done.push({ how, at: clock.t }); },
  });
  const settle = async () => { for (let i = 0; i < 6; i++) await Promise.resolve(); };
  // Runs the clock on in steps of a 24th: the film and (once told to) the clip play, frames come, timers and the
  // watch fire.
  async function pass(ms) {
    const end = clock.t + ms;
    while (clock.t < end - 1e-9) {
      const dt = Math.min(1000 / fps, end - clock.t);
      clock.t += dt;
      if (!page.hidden) w.watch.tick();
      if (!film.paused && !film.stand && !page.hidden && film._src) {
        film.currentTime = Math.min(film.currentTime + dt / 1000, (OPENING_DATA.film.frames - 1) / fps);
        if (film.currentTime >= (OPENING_DATA.film.frames - 1) / fps - 1e-9) { film.ended = true; film.paused = true; }
        film.waiting.splice(0).forEach((fn) => fn(clock.t, { mediaTime: film.currentTime }));
      }
      if (seen.clip && !page.hidden) clip.currentTime += clipRate * dt / 1000;
      for (;;) {
        const due = timers.filter((x) => x.at <= clock.t + 1e-9).sort((a, b) => a.at - b.at)[0];
        if (!due) break;
        timers.splice(timers.indexOf(due), 1);
        due.fn();
      }
      await settle();
    }
  }
  // Runs on until the opening's own second reaches t (a minute of the clock at most).
  async function to(t) {
    const end = clock.t + 60000;
    while (r.at() < t && !seen.done.length && clock.t < end) await pass(1000 / fps);
    assert.ok(r.at() >= t || seen.done.length, "the opening came to " + t + " s");
  }
  return { r, clock, page, film, clip, seen, w, storage, pass, to, settle, lose: () => lost(), duration };
}

test("a long task while loading counts toward the watch", () => {
  const clock = { t: 0 }, page = { hidden: false };
  const w = watchOn(clock, page);
  w.pass(500);
  clock.t += 3600;          // the main thread busy for 3.6 s, no tick in between
  w.watch.tick();
  assert.equal(w.root.classList.has.has("opening"), false, "4.1 s shown: the page is given");
  assert.ok(w.watch.stood() >= 4000);
});

test("the page's corner and his feet go the way Blender's do", () => {
  const near = (a, b, what) => assert.ok(Math.abs(a - b) < 1e-3, what + ": " + a + " against " + b);
  for (const v of VECTORS.views) {
    for (const s of v.seconds) {
      const at = v.view.join("x") + " at " + s.t;
      const c = OPENING.corner(s.t, v.view, OPENING_DATA), f = OPENING.feet(s.t, v.view, OPENING_DATA);
      near(c[0], s.c[0], "corner x in " + at); near(c[1], s.c[1], "corner y in " + at);
      near(f[0], s.feet[0], "feet x in " + at); near(f[1], s.feet[1], "feet y in " + at);
    }
  }
});

test("his feet rise out of the lower edge as the timeline's `up` says, and stand on his reach once he has landed", () => {
  const tl = OPENING_DATA, v = [1440, 810], p = VIEW.pixel({ w: 1440, h: 810 });
  const rest = OPENING.feet(tl.beats.down, v, tl);
  for (const [t, h] of tl.up) {
    const f = OPENING.feet(t, v, tl);
    if (t < tl.beats.down) assert.ok(Math.abs(f[1] - rest[1] - h * p) < 1e-6, "at " + t + ": " + (f[1] - rest[1]) / p + " of his pixels against " + h);
    assert.ok(Math.abs(f[0] - rest[0]) < 1e-9, "straight up at " + t);
  }
  assert.deepEqual(OPENING.feet(tl.beats.held - 0.01, v, tl), rest, "standing until he holds the corner");
});

test("the film's box puts his hand on the sheet's own curled corner in every frame he holds it", () => {
  // The real film, and a film of a chosen shape whose feet stand far from its middle (a stand-in, so that which way
  // the film's feet are counted shows): opening-data.js counts them from a half's lower left, x right and y up.
  const odd = { ...OPENING_DATA, film: { ...OPENING_DATA.film, w: 400, h: 640, feet: [90, 70] } };
  for (const tl of [OPENING_DATA, odd]) for (const view of [[1440, 810], [400, 780]]) {
    const f = tl.film;
    for (let k = Math.ceil(tl.beats.held * tl.fps); k <= tl.beats.out * tl.fps; k++) {
      const t = k / tl.fps, st = OPENING.state(t, view, tl, DOOR), b = OPENING.box(st, tl), s = st.p / f.px;
      const feet = [b.x + f.feet[0] * s, b.y + f.feet[1] * s];
      const hand = [feet[0] + tl.hand[0] * st.p, feet[1] + tl.hand[1] * st.p];
      const R = tl.turn.radius * st.p, held = SHEET.curl(0, 0, st.c, view, R, tl.turn.tilt);
      const off = Math.hypot(hand[0] - held[0], hand[1] - held[1]);
      assert.ok(off < 0.5, view.join("x") + " at " + t.toFixed(3) + ": his hand " + off.toFixed(2) + " points from the corner");
      assert.ok(Math.abs(b.w / b.h - f.w / f.h) < 1e-9, "the film keeps its shape");
    }
  }
});

test("the scene's clip plays before the corner lifts, and the greeting is not typed before the door has opened", async () => {
  const tl = OPENING_DATA;
  for (const view of [[1440, 810], [1000, 900], [2560, 1080], [400, 780]]) {
    const R = tl.turn.radius * VIEW.pixel({ w: view[0], h: view[1] });
    for (let k = 0; k <= 15 * tl.fps; k++) {
      const t = k / tl.fps, st = OPENING.state(t, view, tl, DOOR);
      if (t >= tl.beats.lift) assert.equal(st.clip, true, "the clip plays at " + t);
      if (t < tl.clip.start + DOOR) assert.equal(st.text, false, "no greeting at " + t + ", the door opens at " + (tl.clip.start + DOOR));
      assert.equal(st.done, SHEET.gone(st.c, view, R, tl.turn.tilt), "done only when the sheet is gone, at " + t);
    }
  }
  // In the run, the greeting follows the clip's own clock: a clip behind the opening's keeps it waiting.
  const o = openingRun();
  await o.pass(800);
  await o.to(tl.clip.start + 0.1);
  assert.equal(o.seen.clip, 1, "the clip is told to play");
  await o.pass(20000);
  assert.equal(o.seen.text.length, 1);
  assert.equal(o.seen.text[0].typed, true);
  assert.ok(o.seen.text[0].clip >= DOOR, "typed at the clip's second " + o.seen.text[0].clip + ", its door at " + DOOR);
});

test("a clip that lags behind the opening keeps the greeting until its own door", async () => {
  const o = openingRun({ clipRate: 0.5 });
  await o.pass(800);
  await o.pass(30000);
  assert.equal(o.seen.text.length, 1, "the greeting comes in the end");
  assert.ok(o.seen.text[0].clip >= DOOR, "typed at the clip's second " + o.seen.text[0].clip + ", its door at " + DOOR);
  const stood = openingRun({ clipRate: 0 });
  await stood.pass(800);
  await stood.pass(20000);
  assert.equal(stood.seen.text.length, 1, "a clip that stands for good does not keep it for ever");
});

test("the bar's Download and wordmark come forward together once he has left the view", () => {
  const tl = OPENING_DATA, v = [1440, 810];
  assert.equal(OPENING.state(tl.beats.out - 0.05, v, tl, DOOR).download, false, "not while he is in the view");
  assert.equal(OPENING.state(tl.beats.out, v, tl, DOOR).download, true, "as he leaves it");
  assert.equal(OPENING.state(tl.beats.out - 0.05, v, tl, DOOR).word, false);
  assert.equal(OPENING.state(tl.beats.out, v, tl, DOOR).word, true);
});

test("he does not come before the plain terminal has stood for 0.7 s, however fast the load", async () => {
  const o = openingRun();
  await o.pass(650);
  assert.equal(o.seen.shown, 0, "everything is loaded, and he waits");
  assert.equal(o.seen.draws.length, 0, "the terminal is still the page's own");
  await o.pass(200);
  assert.equal(o.seen.shown, 1, "he comes");
  assert.equal(o.storage.getItem("cozydev.opening"), "1", "the visit is seen when he first shows");
  assert.ok(o.seen.draws.length > 0);
});

test("a visit the watch gave up on is not marked as seen", async () => {
  const o = openingRun({ film: { readyState: 1 } });
  await o.pass(4200);
  assert.equal(o.w.root.classList.has.has("opening"), false, "the page is given");
  assert.deepEqual(o.seen.done.map((d) => d.how), ["none"]);
  o.film.readyState = 4;
  await o.pass(2000);
  assert.equal(o.seen.shown, 0);
  assert.equal(o.storage.getItem("cozydev.opening"), null);
  assert.equal(o.seen.draws.length, 0);
});

test("any key, press or scroll ends the opening, and the page is whole within half a second", async () => {
  const o = openingRun();
  await o.pass(800);
  await o.to(7);
  o.r.skip();
  const at = o.clock.t;
  assert.equal(o.film.src, "", "his film is taken away at once");
  assert.equal(o.clip.currentTime, DOOR - 0.3, "the clip is a little before its door");
  assert.equal(o.seen.clip, 1, "and plays");
  assert.deepEqual(o.seen.text.map((x) => x.typed), [false], "the greeting stands at once");
  await o.pass(500);
  assert.deepEqual(o.seen.done.map((d) => d.how), ["skip"]);
  assert.ok(o.seen.done[0].at - at <= 500, "whole after " + (o.seen.done[0].at - at) + " ms");
  assert.equal(o.seen.removed, 1, "the sheet is taken out");
  assert.equal(o.w.root.classList.has.has("opening"), false, "the page scrolls");
  const last = o.seen.draws.at(-1);
  assert.equal(OPENING.state(last.t, [1440, 810], OPENING_DATA, DOOR).done, true, "the sheet ran on until it was gone");
  o.r.skip();
  await o.pass(1000);
  assert.equal(o.seen.done.length, 1, "once");
});

test("a press before he has come gives the page at once", async () => {
  const o = openingRun();
  await o.pass(300);
  o.r.skip();
  assert.equal(o.w.root.classList.has.has("opening"), false);
  await o.pass(2000);
  assert.equal(o.seen.shown, 0);
  assert.deepEqual(o.seen.done.map((d) => d.how), ["none"]);
});

test("a film that is refused its play gives the page at once", async () => {
  const o = openingRun({ film: { refuse: true } });
  await o.settle();
  assert.equal(o.w.root.classList.has.has("opening"), false);
  assert.deepEqual(o.seen.done.map((d) => d.how), ["none"]);
  assert.equal(o.w.given.length, 1, "the page is given as without an opening");
  await o.pass(2000);
  assert.equal(o.seen.draws.length, 0);
  assert.equal(o.seen.shown, 0);
});

test("a film that stands for a second and a half ends the opening as a skip does", async () => {
  const o = openingRun();
  await o.pass(800);
  await o.to(3);
  o.film.stand = true;
  await o.pass(1400);
  assert.equal(o.seen.done.length, 0, "a film that stood a little is waited for");
  o.film.stand = false;
  await o.pass(500);
  o.film.stand = true;
  await o.pass(1600);
  assert.equal(o.clip.currentTime >= DOOR - 0.3, true, "the clip is sought to its door");
  await o.pass(500);
  assert.deepEqual(o.seen.done.map((d) => d.how), ["skip"]);
  assert.equal(o.film.src, "");
});

test("while the tab is hidden the opening stands, and goes on from there", async () => {
  const o = openingRun();
  await o.pass(800);
  await o.to(4);
  const t = o.r.at(), draws = o.seen.draws.length;
  o.page.hidden = true; o.r.hidden(true);
  assert.equal(o.film.paused, true);
  await o.pass(20000);
  assert.equal(o.seen.draws.length, draws, "nothing is drawn");
  assert.equal(o.seen.done.length, 0, "no stall is counted");
  o.page.hidden = false; o.r.hidden(false);
  assert.equal(o.film.paused, false);
  await o.pass(200);
  assert.ok(o.r.at() > t && o.r.at() < t + 0.3, "it goes on from " + t + ", at " + o.r.at());
  // and after the film, on its own clock
  await o.to(11);
  const u = o.r.at();
  o.page.hidden = true; o.r.hidden(true);
  await o.pass(5000);
  o.page.hidden = false; o.r.hidden(false);
  await o.pass(100);
  assert.ok(o.r.at() < u + 0.2, "the clock after the film stood too: " + u + " then " + o.r.at());
});

test("a view that changes shape is laid again at the same second and still ends whole", async () => {
  const o = openingRun();
  await o.pass(800);
  await o.to(7);
  const t = o.r.at();
  o.r.resize({ w: 400, h: 780 }, 3);
  assert.deepEqual(o.seen.sizes.at(-1), [400, 780]);
  const d = o.seen.draws.at(-1);
  assert.equal(d.t, t, "drawn again at the same second");
  assert.deepEqual(d.c, OPENING.corner(t, [400, 780], OPENING_DATA), "where the corner is in the new view");
  await o.pass(10000);
  assert.deepEqual(o.seen.done.map((x) => x.how), ["whole"]);
  const last = o.seen.draws.at(-1);
  assert.equal(OPENING.state(last.t, [400, 780], OPENING_DATA, DOOR).done, true, "it ends when the sheet has left the new view");
});

test("a lost context ends the opening and leaves the page scrollable", async () => {
  const o = openingRun();
  await o.pass(800);
  await o.to(6);
  o.lose();
  assert.deepEqual(o.seen.done.map((d) => d.how), ["lost"]);
  assert.equal(o.w.root.classList.has.has("opening"), false);
  assert.equal(o.film.src, "");
  assert.equal(o.seen.clip, 1, "the clip plays");
  assert.deepEqual(o.seen.text.map((x) => x.typed), [false]);
  const draws = o.seen.draws.length;
  await o.pass(2000);
  assert.equal(o.seen.draws.length, draws, "nothing more is drawn");
});

test("a page whose script came after the watch gave up leaves no listener behind", () => {
  const live = [];   // [where and event, listener], as the browser keeps them: a removal of what is not there is nothing
  const on = (where) => ({
    addEventListener(e, fn) { live.push([where + e, fn]); },
    removeEventListener(e, fn) { const k = live.findIndex(([n, f]) => n === where + e && f === fn); if (k >= 0) live.splice(k, 1); },
  });
  const element = () => ({
    style: {}, className: "", readyState: 0, currentTime: 0, setAttribute() {}, removeAttribute() {}, remove() {}, load() {}, pause() {},
    play: () => new Promise(() => {}), requestVideoFrameCallback() {}, addEventListener() {},
  });
  const root = { ...fakeEl(), clientWidth: 1440 };
  root.classList.add("opening");
  const ctx = vm.createContext({
    console, ...on("window:"), location: { search: "" }, performance: { now: () => 0 }, setTimeout() {}, innerWidth: 1440,
    innerHeight: 900, devicePixelRatio: 2,
    document: { ...on("document:"), documentElement: root, hidden: false, fonts: { load: () => Promise.resolve() },
      body: { appendChild() {} }, createElement: element, getElementById: () => ({ remove() {}, classList: fakeEl().classList }),
      querySelector: () => null },
  });
  ctx.window = ctx;
  for (const f of ["view.js", "sheet.js", "gate.js", "opening.js"]) vm.runInContext(readFileSync(join(here, "..", "src", "js", f), "utf8"), ctx, { filename: f });
  ctx.SHEET.mount = () => ({ size() {}, face() {}, film() {}, draw() {}, lost() {}, remove() {} });
  ctx.OPENING_DATA = OPENING_DATA;
  ctx.CLIPS = { welcome: { marks: { door: DOOR } } };
  ctx.GATE.watching = ctx.GATE.watch({ root, now: () => 0, hidden: () => false, limit: 4000 });
  ctx.GATE.watching.give();
  ctx.OPENING.begin({ clip: () => ({ readyState: 4, currentTime: 0 }), onClip() {}, onText() {} });
  const left = live.map(([k]) => k);
  assert.deepEqual(left, [], "listening still: " + left.join(", "));
});

test("a whole opening draws on the film's frames, runs on after them until the sheet is gone, and ends once", async () => {
  const o = openingRun();
  await o.pass(800);
  await o.pass(16000);
  assert.deepEqual(o.seen.done.map((d) => d.how), ["whole"]);
  const ts = o.seen.draws.map((d) => d.t);
  assert.ok(ts.every((t, i) => i === 0 || t >= ts[i - 1]), "its seconds only go on");
  assert.equal(OPENING.state(ts.at(-1), [1440, 810], OPENING_DATA, DOOR).done, true);
  assert.equal(OPENING.state(ts.at(-2), [1440, 810], OPENING_DATA, DOOR).done, false, "the last but one still had sheet in the view");
  assert.ok(ts.at(-1) > OPENING_DATA.film.from + o.duration, "it ran on after the film");
  assert.equal(o.seen.removed, 1);
  assert.equal(o.film.src, "");
  assert.equal(o.w.root.classList.has.has("opening"), false);
});

test("the page turns the sheet as Blender does", () => {
  const near = (a, b, what) => assert.ok(Math.abs(a - b) < 1e-3, what + ": " + a + " against " + b);
  for (const v of VECTORS.views) {
    for (const s of v.seconds) {
      const at = v.view.join("x") + " at " + s.t;
      const c = SHEET.corner(s.t, v.view, VECTORS.timeline);
      near(c[0], s.c[0], "corner x in " + at); near(c[1], s.c[1], "corner y in " + at);
      near(SHEET.front(Math.hypot(s.c[0], s.c[1]), v.R, v.tilt), s.F, "front in " + at);
      for (const pt of s.points) {
        const got = SHEET.curl(pt.at[0], pt.at[1], s.c, v.view, v.R, v.tilt);
        pt.curl.forEach((x, k) => near(got[k], x, "curl of " + pt.at + " in " + at));
      }
      assert.equal(SHEET.gone(s.c, v.view, v.R, v.tilt), s.gone, "gone in " + at);
    }
  }
});

test("the corner sets off from the hold standing still", () => {
  const tl = VECTORS.timeline, { held, go } = tl.beats, d = 1e-3;
  for (const v of VECTORS.views) {
    const at = (t) => SHEET.corner(t, v.view, tl);
    const dist = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);
    const start = dist(at(held + d), at(held)) / d, mean = dist(at(go), at(held)) / (go - held);
    assert.ok(start < 0.1 * mean, v.view.join("x") + ": " + start + " points a second at the hold against a mean of " + mean);
  }
});

// The opening's numbers (opening-data.js, written by film.py with the man's film) against the timeline the vectors
// file was made from, so the page runs the beats Blender filmed.
test("the page's numbers are the timeline's, and his feet stand inside the film's box", () => {
  const ctx = vm.createContext({});
  ctx.window = ctx;
  vm.runInContext(readFileSync(join(here, "..", "src", "js", "opening-data.js"), "utf8"), ctx, { filename: "opening-data.js" });
  const data = JSON.parse(JSON.stringify(ctx.OPENING_DATA ?? {}));
  const tl = VECTORS.timeline;
  for (const key of Object.keys(tl)) assert.deepEqual(data[key], tl[key], "the field " + key);
  const film = data.film ?? {};
  assert.ok(film.w > 0 && film.h > 0, "the film has a size: " + film.w + " x " + film.h);
  const [x, y] = film.feet ?? [];
  assert.ok(x >= 0 && x < film.w && y >= 0 && y < film.h, "his feet " + film.feet + " in a box of " + film.w + " x " + film.h);
  const { up, out } = tl.beats;
  assert.ok(film.from <= up, "the film starts by " + up + ", not at " + film.from);
  assert.ok(film.from + film.frames / tl.fps >= out, "the film runs to " + (film.from + film.frames / tl.fps) + ", past " + out);
});

test("a drawing that throws ends the opening with the page whole and scrollable", async () => {
  let n = 0, thrown = 0;
  const o = openingRun({ sheet: { draw(c) { n += 1; if (n === 40) { thrown += 1; throw new Error("a fault in the drawing"); } } } });
  await o.pass(800);
  await o.pass(20000);
  assert.equal(thrown, 1);
  assert.deepEqual(o.seen.done.map((d) => d.how), ["lost"]);
  assert.equal(o.w.root.classList.has.has("opening"), false, "the page scrolls");
  assert.ok(o.seen.text.length === 1, "the greeting stands");
});

test("a tab put away between his film's play and its answer keeps the film standing", async () => {
  let answer = null;
  const o = openingRun({ film: { play() {
    this.plays += 1;
    if (this.plays === 2) return new Promise((ok) => { answer = () => { this.paused = false; ok(); }; });
    this.paused = false;
    return Promise.resolve();
  } } });
  for (let i = 0; i < 200 && !answer; i++) await o.pass(1000 / 24);
  assert.ok(answer, "he was asked to play");
  o.page.hidden = true;
  o.r.hidden(true);
  answer();
  await o.settle();
  assert.equal(o.film.paused, true, "the film stands while the tab is away");
});

test("a welcome clip that has fetched no frame is asked to play once, stood again at its start, and he comes", async () => {
  const o = openingRun({ clip: { readyState: 1, paused: true, plays: 0,
    play() { this.plays += 1; this.paused = false; this.readyState = 4; this.currentTime = 0.2; return Promise.resolve(); },
    pause() { this.paused = true; } } });
  await o.pass(2000);
  assert.equal(o.clip.plays, 1);
  assert.equal(o.clip.paused, true);
  assert.equal(o.clip.currentTime, 0, "it stands at its start under the terminal");
  assert.equal(o.seen.shown, 1, "he came");
});

test("dragging the window's edge lays the sheet each time and paints the terminal again only once it stands", async () => {
  const o = openingRun();
  await o.pass(800);
  await o.to(6);
  const before = o.seen.paints;
  for (let i = 0; i < 30; i++) { o.r.resize({ w: 1440 - 10 * i, h: 810 }, 2); await o.pass(1000 / 60); }
  assert.equal(o.seen.paints, before, "nothing painted while it moves");
  assert.deepEqual(o.seen.sizes.at(-1), [1150, 810], "the sheet follows every change");
  await o.pass(1000);
  assert.equal(o.seen.paints, before + 2, "both faces painted once, after it stood");
});

test("a fault while the sheet is first laid gives the page whole and scrollable", async () => {
  let n = 0;
  const o = openingRun({ sheet: { size() { n += 1; throw new Error("no room for the sheet"); } } });
  await o.pass(3000);
  assert.equal(n, 1);
  assert.deepEqual(o.seen.done.map((d) => d.how), ["lost"]);
  assert.equal(o.w.root.classList.has.has("opening"), false, "the page scrolls");
});

test("once the opening is over nothing is still asked of his film's frames", async () => {
  const o = openingRun();
  await o.pass(800);
  await o.pass(20000);
  assert.deepEqual(o.seen.done.map((d) => d.how), ["whole"]);
  assert.equal(o.film.waiting.length, 0, "no frame callback left waiting");
});

test("a skip leaves nothing asked of his film's frames", async () => {
  const o = openingRun();
  await o.pass(800);
  await o.to(7);
  o.r.skip();
  await o.pass(2000);
  assert.equal(o.film.waiting.length, 0, "no frame callback left waiting");
});
