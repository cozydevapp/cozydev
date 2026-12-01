// The second sheet's cards: small clips that play only while their card is in view (STAGE.Cards decides which, four
// at a time on a computer and two in a phone, the window's own counted), and the one drawn card, Another tab needs
// you, whose tabs answer one at a time while it is in view. Both stand when the page is held, and under reduced
// motion every card shows its still.
window.CARDS = (function () {
  "use strict";
  var QUARTER = 0.25, STEP_MS = 6000;
  // The light's colours, as the window's (track 4, LightColors.swift): the first, and the one 0.4 along the three.
  var LIGHTS = {
    ask: ["#ffcf6b", "#ff8fa3", "#c79bff"],
    done: ["#5dffb0", "#3fd6c9", "#a87bff"],
  };
  // The demo's turns: a background tab (1 or 2) gets its answer, asking and done in turn.
  var TURNS = [[1, "ask"], [2, "done"], [1, "done"], [2, "ask"]];

  function mix(a, b, f) {
    var out = "#";
    for (var i = 1; i < 7; i += 2) {
      var x = parseInt(a.substr(i, 2), 16), y = parseInt(b.substr(i, 2), 16);
      out += ("0" + Math.round(x + (y - x) * f).toString(16)).slice(-2);
    }
    return out;
  }

  // The most cards that may move at once: the cap less the window's own while it is in view.
  function room(handheld, windowInView) { return (handheld ? 2 : 4) - (windowInView ? 1 : 0); }

  // The drawn card. Its tabs are the window's kind (same classes, same CSS): each carries a light, and a turn lays
  // the answer on one of them and takes it from the last.
  function Tabs(box) {
    var tabs = [].slice.call(box.querySelectorAll(".tab")), turn = 0, timer = 0, running = false;
    tabs.forEach(function (tab) {
      var light = document.createElement("span"), arc = document.createElement("span"), tint = document.createElement("span"), conic = document.createElement("span");
      light.className = "light"; tint.className = "tint"; arc.className = "arc"; conic.className = "conic";
      arc.appendChild(conic); light.appendChild(tint); light.appendChild(arc);
      tab.insertBefore(light, tab.firstChild);
    });

    function clear() {
      tabs.forEach(function (tab) {
        tab.classList.remove("answer", "faint");
        tab.querySelector(".dot").dataset.state = "work";
      });
    }
    function lay(n, kind, how) {
      var tab = tabs[n], cols = LIGHTS[kind], c1 = cols[0];
      tab.style.setProperty("--c1", c1);
      tab.style.setProperty("--c2", mix(cols[0], cols[1], 0.8));
      tab.style.setProperty("--bright", mix(c1, "#ffffff", 0.3));
      tab.style.setProperty("--wait", "0s");
      tab.querySelector(".dot").dataset.state = kind;
      void tab.offsetWidth;
      tab.classList.add(how);
    }
    function next() {
      clear();
      var t = TURNS[turn++ % TURNS.length];
      lay(t[0], t[1], "answer");
      timer = setTimeout(next, STEP_MS);
    }
    // Standing: the first turn as it ends, faint, with nothing moving.
    function stand() { clear(); lay(TURNS[0][0], TURNS[0][1], "faint"); }

    // run(true) goes on from where it stood; run(false) stops the clock and the animation where they are.
    this.run = function (on) {
      if (on === running) return;
      running = on;
      box.classList.toggle("stopped", !on);
      clearTimeout(timer);
      if (on) { if (!tabs.some(function (t) { return t.classList.contains("answer"); })) next(); else timer = setTimeout(next, STEP_MS); }
    };
    this.stand = function () { running = false; clearTimeout(timer); box.classList.add("stopped"); stand(); };
  }

  function mount() {
    if (typeof document === "undefined" || !window.IntersectionObserver || !window.STAGE || !window.MAIN) return false;
    var root = document.documentElement, clips = window.CLIPS || {};
    var handheld = function () { return root.classList.contains("handheld"); };
    var reduce = window.matchMedia ? matchMedia("(prefers-reduced-motion: reduce)") : null;
    var windowIn = false, held = false;
    var cards = {}, demo = null, demoSeen = false;

    var stage = new STAGE.Cards({
      most: room(handheld(), false),
      play: function (key) {
        var v = cards[key].video, c = clips[key];
        if (!c) return;
        if (!v.getAttribute("src")) v.src = c.src;
        var p = v.play();
        if (p && p.catch) p.catch(function () {});
      },
      pause: function (key) { cards[key].video.pause(); },
    });

    [].slice.call(document.querySelectorAll(".card[data-clip]")).forEach(function (el) {
      cards[el.dataset.clip] = { el: el, video: el.querySelector("video") };
    });
    var tabsBox = document.getElementById("tabsdemo");
    if (tabsBox) demo = new Tabs(tabsBox);

    function settle() {
      var still = !!(reduce && reduce.matches);
      stage.room(room(handheld(), windowIn));
      stage.hold(held || still);
      if (demo) {
        if (still) demo.stand();
        else demo.run(demoSeen && !held);
      }
    }

    var io = new IntersectionObserver(function (entries) {
      entries.forEach(function (e) {
        if (e.target === tabsBox || e.target.contains(tabsBox)) { demoSeen = e.isIntersecting; }
        var key = e.target.dataset.clip;
        if (key && cards[key]) stage.seen(key, e.isIntersecting);
      });
      settle();
    }, { threshold: QUARTER });
    Object.keys(cards).forEach(function (k) { io.observe(cards[k].el); });
    if (tabsBox) io.observe(tabsBox.parentNode);

    api.settle = settle;
    // The handheld class may be set after load: it is read again when the screen turns or changes size.
    addEventListener("resize", settle);
    addEventListener("orientationchange", settle);
    MAIN.held(function (on) { held = on; settle(); });
    MAIN.windowInView(function (on) { windowIn = on; settle(); });
    if (reduce && reduce.addEventListener) reduce.addEventListener("change", settle);
    return true;
  }

  var api = { mount: mount, room: room, mix: mix, TURNS: TURNS, settle: function () {} };
  if (typeof document !== "undefined" && document.getElementById) mount();
  return api;
})();
