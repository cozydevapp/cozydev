// The six highlights the window shows, in the design's order ("Höjdpunkterna"): the clip (a name in js/clips.js),
// the choice's words, the sentence (laid as a comment under the greeting), the three tabs' states when it begins,
// the terminal's first lines, and what happens on the clip's own clock. Every event's t is in seconds of the clip, not of the studio's moment it
// was cut from. The words are the sketch's (skiss/hero.js).
//
// A line is [kind, a, b]: prompt (the band), think (orange, with its dim tail b), say (a white dot), tool (a green dot,
// the tool a in bold, its argument b), gap (an empty row), plain, dim. A tab's state is work, ask, done or idle; tab 0
// is the selected one. A swarm flies from `from` (his cap, in the wide film's points; `fromPhone` in the standing
// one's) to tab `to` in the light's colours.
window.WELCOME = {clip: "welcome", greeting: ["Welcome to cozydev.", "A cozy terminal for your coding agents."]};

window.HIGHLIGHTS = (function () {
  "use strict";
  var ASK = [["plain", " Do you want to make this edit?"], ["plain", " ❯ 1. Yes"], ["dim", "   2. No"],
    ["dim", " Esc to cancel · Tab to amend"]];

  return [
    {
      clip: "another-tab", choice: "Another tab",
      caption: "Claude has finished in a background tab. Your companion sends fireflies up to it, and the tab glows until you switch to it.",
      tabs: ["work", "work", "idle"],
      pre: [["prompt", "rename the package everywhere"], ["think", "Working…", "(1m 4s · esc to interrupt)"], ["tool", "Search", "(212 files)"]],
      // The clip is the site's own moment site-another-tab (site/moments/sea-railway.json) from its 7 s: the swarm's word
      // comes at its 8 s, the clip's 1.0, and the tab is done from then. The app gives every swarm half a second before
      // its gesture, in which he stands his rod against the post, and flies it when the gesture's 0.8 s are out
      // (LightTimeline: the lead, the gesture, then the flight): the clip's 2.3 s, the moment's 9.3 s (tick 224), where
      // he stands and his cap is on again. The tab answers four seconds after that, as in the app.
      // The swarm's `from` is his cap in the film's points from its top left, the top middle of his box: the wide film
      // (1440 x 810) has his box at 1201,602, 27 x 23, so from is 1214.5,604 (his box's x + 13.5, y + 2 as before); the
      // standing film (400 x 780, `fromPhone`) has it at 161,581, so 174.5,583. Both read with `scripts/theme what
      // Themes/sea-railway --moments site/moments/sea-railway.json --moment site-another-tab --time 9.3 --size 1440x810
      // --pixels man` (and `--size 400x780`). The window lays them on its own box with VIEW.cover, which the film covers.
      events: [
        { t: 1.0, tab: [1, "done"] },
        { t: 2.3, swarm: { to: 1, light: "done", from: [1214.5, 604], fromPhone: [174.5, 583] } },
        { t: 5, lines: [["tool", "Update", "(38 files)"]] },
      ],
    },
    {
      clip: "the-context", choice: "The context",
      caption: "Claude’s context fills. For every tenth of it your companion chops a log for the pile.",
      tabs: ["work", "idle", "idle"],
      pre: [["prompt", "write the importer"], ["think", "Working…", "(2m 10s · esc to interrupt)"], ["tool", "Read", "(docs/format.md)"]],
      events: [
        { t: 3, lines: [["tool", "Update", "(src/import/reader.ts)"]] },
        { t: 15, lines: [["tool", "Update", "(src/import/rows.ts)"]] },
        { t: 23, lines: [["tool", "Bash", "(npm test)"]] },
      ],
    },
    {
      clip: "a-question", choice: "A question",
      caption: "Claude has a question. Your companion runs up the lighthouse and lights it orange.",
      tabs: ["work", "work", "idle"],
      pre: [["prompt", "rename greet to welcome in hello.py"], ["think", "Pondering…", "(4s · esc to interrupt)"],
        ["say", "I'll rename it in hello.py and its one caller."], ["gap"], ["tool", "Update", "(hello.py)"]],
      events: [{ t: 0.7, lines: ASK, tab: [0, "ask"] }],
    },
    {
      clip: "his-own-day", choice: "A day of their own",
      caption: "While Claude works, your companion lives a day of their own. Here they climb onto the roof, ski off the eave and take the jump with a backflip.",
      tabs: ["work", "done", "idle"],
      pre: [["prompt", "migrate the settings store"], ["think", "Working…", "(38s · esc to interrupt)"]],
      events: [
        { t: 1, lines: [["tool", "Read", "(src/store/settings.ts)"]] },
        { t: 7, lines: [["tool", "Update", "(src/store/settings.ts)"]] },
        { t: 13, lines: [["tool", "Bash", "(npm test)"]] },
        { t: 18, lines: [["say", "The tests pass. Moving the old keys over."]] },
        { t: 23, lines: [["tool", "Update", "(src/store/migrate.ts)"]] },
      ],
    },
    {
      clip: "a-question-at-night", choice: "A question at night",
      caption: "A question at night. Your companion lights a paper lantern and lets it go.",
      tabs: ["ask", "idle", "idle"],
      pre: [["prompt", "ship the release notes"], ["say", "The notes are written. One thing before I publish."], ["gap"],
        ["tool", "Update", "(NOTES.md)"]].concat(ASK.slice(0, 3)),
      events: [],
    },
    {
      clip: "commits", choice: "Commits",
      caption: "Claude commits, and the day’s first twelve commits plant mushrooms in the garden, and your companion conjures up the ones after.",
      tabs: ["work", "idle", "idle"],
      pre: [["prompt", "commit what we have, one commit a change"], ["think", "Working…", "(52s · esc to interrupt)"]],
      events: [
        { t: 0.5, lines: [["tool", "Bash", "(git commit -m \"Rename greet to welcome\")"]] },
        { t: 2, lines: [["tool", "Bash", "(git commit -m \"Move the settings store\")"]] },
        { t: 3.5, lines: [["tool", "Bash", "(git commit -m \"Read rows in the importer\")"]] },
        { t: 9, lines: [["say", "Twelve commits, one for each change."]] },
      ],
    },
  ];
})();
