// The hand-over: cozydev is a Mac app, so on a phone or a tablet the download button is not offered. It reads "Send the
// link to your Mac" and hands https://cozydev.io over, by the system's share sheet, or by the clipboard, or by showing
// the address as text that can be selected. What is a handheld is decided by the device and not by the screen's
// width, and the answer stands in the page's head before the first drawing (the script after this one in <head>).
// Without script the button stays the link to the download, which is what it is on a Mac.
window.HANDOFF = (function () {
  "use strict";
  var LINK = "https://cozydev.io", WORDS = "Send the link to your Mac", COPIED = "Link copied";

  // A phone says so in its user agent. An iPad says it is a Mac, and is told apart by its touch screen.
  function handheld(userAgent, touchPoints) {
    var ua = String(userAgent || "");
    if (/iPhone|iPad|iPod|Android/.test(ua)) return true;
    return /Macintosh/.test(ua) && touchPoints > 1;
  }

  // The way the link leaves: the share sheet, the clipboard, or the page's own text.
  function way(nav) {
    if (nav && typeof nav.share === "function") return "share";
    if (nav && nav.clipboard && typeof nav.clipboard.writeText === "function") return "copy";
    return "show";
  }

  // The arrow of a hand-over: out of a box, not down to a line.
  var SEND = "M8 10V2.4M4.8 5.4 8 2.2l3.2 3.2M3 8.5V13h10V8.5";

  // Changes each button to hand the link over. The address stays an href too, so that a long press still offers it.
  // The two places that speak (the copied note and the shown address) are made now, empty, so that a screen reader
  // that watches them hears what comes into them.
  function bind(buttons, nav) {
    nav = nav || (typeof navigator !== "undefined" ? navigator : {});
    [].slice.call(buttons).forEach(function (button) {
      var doc = button.ownerDocument, label = button.querySelector("span"), icon = button.querySelector("path"), timer = 0;
      // A button with little room (the bar's) names shorter words of its own.
      var words = (button.getAttribute && button.getAttribute("data-words")) || WORDS;
      var note = doc.createElement("span"), shown = doc.createElement("span");
      note.className = "sr";
      shown.className = "link-shown";
      [note, shown].forEach(function (e) { e.setAttribute("role", "status"); e.setAttribute("aria-live", "polite"); });
      button.parentNode.insertBefore(shown, button.nextSibling);
      button.parentNode.insertBefore(note, button.nextSibling);
      if (label) label.textContent = words;
      if (icon) icon.setAttribute("d", SEND);
      button.setAttribute("href", LINK);
      // It does a thing rather than going somewhere, so a reader is told it is a button.
      button.setAttribute("role", "button");
      button.classList.add("handover");
      function show() { shown.textContent = LINK; }
      function copied() {
        if (label) label.textContent = COPIED;
        note.textContent = COPIED;
        clearTimeout(timer);
        timer = setTimeout(function () { if (label) label.textContent = words; note.textContent = ""; }, 2600);
      }
      // A call that throws on the spot (an insecure page, a refused permission) falls to the address like one that
      // is rejected later.
      function attempt(call, done, failed) {
        var out;
        try { out = Promise.resolve(call()); } catch (err) { return failed(err); }
        out.then(done, failed);
      }
      button.addEventListener("click", function (e) {
        e.preventDefault();
        var how = way(nav);
        // A closed sheet is a refusal of the person's own and is not an error.
        if (how === "share") attempt(function () { return nav.share({ url: LINK }); }, function () {},
          function (err) { if (!err || err.name !== "AbortError") show(); });
        else if (how === "copy") attempt(function () { return nav.clipboard.writeText(LINK); }, copied, show);
        else show();
      });
      // It is announced as a button, so Space presses it as it presses a button.
      button.addEventListener("keydown", function (e) {
        if (e.key === " " || e.key === "Spacebar") { e.preventDefault(); if (!e.repeat) button.click(); }
      });
    });
  }

  if (typeof document !== "undefined" && document.documentElement && document.addEventListener) {
    document.addEventListener("DOMContentLoaded", function () {
      if (document.documentElement.classList.contains("handheld")) bind(document.querySelectorAll("a.download"));
    });
  }

  return { handheld: handheld, way: way, bind: bind };
})();
