# Sharing a theme

The person has made a theme in their work folder and wants it to come with cozydev, for everyone who has it. This
file is the way, from choosing the theme to the issue where the answer comes. It is a sitting with them, as a first
theme is (`SKILL.md`, "Your first theme"): ask with your question tool where you have one, keep to their words, and
say what the engine's words mean for the scene, or leave them out.

**Nothing leaves their computer but by their own hand.** The tool writes one file and opens a form in their browser;
the person drops the file there and presses Create. Never send it yourself: no upload, no `gh`, no `git push`, no
filling in the form for them, and never tick its boxes for them or tell them it is fine to.

**Call the tool plainly from the work folder,** the folder that holds `Themes/`, one command a call: `cozydev-theme
share Themes/<name>`, never after a `cd`, never joined to another command with `&&`, `;` or a pipe. Then each
question Claude Code asks before a command runs shows that one command, and the person knows what they allow.

## 1. Which theme

Their themes are the folders in `Themes/` with a `manifest.json`, but for the five that ship with cozydev (Lighthouse,
Deepwood, Mountain Hut, Sea Railway, Lagoon), which lie there to be read. Read each one's title from `cozy.theme` in its
sources, and ask which one with your question tool, by title and folder. With one theme, ask whether it is that one.

With none, say so plainly: there is no theme of their own here yet. Offer to make one now (`SKILL.md`, "Your first
theme"), and to share it once it stands.

Then ask whether they have shared this theme before. If they have, it already has an issue, and the new file goes
there, never in a new issue: run `cozydev-theme share Themes/<name>` without `--open`, and steps 2 to 5 hold as for a first
time. Then tell them where the file is (the tool's line `share: wrote …` names it, in `share/` in the work folder),
and that they open their issue's page on GitHub, drop the file into a new comment there and press Comment. Step 6 is
not for them.

## 2. The honest word

Say this before anything is run, in your own words:

- cozydev looks at every shared theme by hand. It may say no, or ask for changes, and it promises no time. A theme
  it takes comes with a coming version of cozydev, under Community in the Themes menu, with their name beside it.
- The five are the level a theme is held to.

Then look at the theme yourself, as in a round (`SKILL.md`, "Your first theme", step 3): bake, `check`, and the whole
frame by day, at dusk, at night with the text over it, and at the alarm, the pictures in `shots/<name>/`. Shoot the
one of the five nearest its subject at the same hours into `shots/<that one's name>/` (`shots/lighthouse/` for Lighthouse), and look
at the two side by side.

- **Below the floor for a first theme** (`SKILL.md`, the lines after "Your first theme"): say what is missing, in the
  scene's words ("the light he carries looks the same whether Claude asks or is done"). The rounds that bring it
  there come first, before `share` is run; a theme under the floor is not shared as it is.
- **Above the floor but thin beside the five:** say what would lift it most, two or three things at most and each
  one concrete (a day for the man, weather of its own, the subject drawn closer to the five's detail), and that
  cozydev will hold it to the five. Then the person decides: rounds first, or share it as it is. Never decide for
  them, and never make a yes sound sure.

## 3. The public name and the terms

Read the `author` in the theme's `cozy.theme({… author: …})` and say it: "the theme says it is by <author>". Then say
where that name will stand: beside the theme's title in cozydev's Themes menu, for everyone who has cozydev, and in
cozydev's public repository; the issue they open will also show their GitHub account beside it, and if cozydev takes
the theme, the change that adds it names their GitHub account too (by a private GitHub address for the account,
never their own e-mail). A first name or an alias is fine.

Ask whether to keep it or what to put instead, and let them type the name. Never offer as a choice the name of their
Mac's account, their GitHub account's, the name or e-mail in git's settings, or any name or address you happen to see
on the computer: the public name is theirs to give. Never take one from the five either (their `author` is the man who
made them). When the `author` is still the skeleton's placeholder or is empty, ask the same question openly.

The new name goes into `author` in `cozy.theme` and nowhere else: the tool reads it from there.

Say the terms too, since the form asks the person to confirm them:

- **Their own work.** They made the theme, and it does not draw anyone else's characters, pictures or brands. A theme
  that shows a known figure, a logo or a picture taken from somewhere cannot be shared as it is.
- **MIT.** cozydev takes a shared theme under the MIT licence: anyone may use, change and pass it on, with their name
  kept with it. The skeleton already says `license: "MIT"`. If they do not want that, the theme cannot be shared, and
  it stays theirs under My Themes.

## 4. `cozydev-theme share`

```sh
cozydev-theme share Themes/<name>
```

It bakes the theme, holds it to `check` and to the rules for a shared theme, and writes `share/<id>.share.json` in the
work folder, in a few seconds. It sends nothing. What the scene costs to draw is measured by cozydev when it looks at
the theme, not here.

**When it refuses,** nothing is written. Say what stopped it in the scene's words, put it right with the person, and
run it again:

| it says | what to do |
|---|---|
| it cannot read the list of the themes cozydev ships | the tool is not the app's own: run the `cozydev-theme` of the person's cozydev, by its full path (`SKILL.md`, "The tools") |
| a bake error | fix it as in any round |
| the theme's name is not an id cozydev takes | rename it: 1 to 40 of lower-case letters, digits and `-`, the same in `cozy.theme`'s `name` and in `manifest.json` |
| the manifest's name is not the theme's | make the name in `manifest.json` the one in `cozy.theme` |
| it is the name of a theme cozydev ships | rename it as above: one of the five's names is never shared |
| a source is not a plain file name in the theme folder | move the source into the theme's folder itself and list it there by its plain name |
| `manifest.json` or `moments.json` is a link | find out with the person what it points at, and put a plain copy of the theme's own file in its place |
| the author holds no letter or digit, or is still the skeleton's `YOUR NAME` | step 3 |
| the license is not MIT | step 3, the terms |
| the theme fails `check` | fix what fails, as in any round; a rule is never loosened to let it through |
| the theme is not shared, with a cap named | the theme is larger than a shared file may be: take out what it does not use, or make it smaller |

**It warns and goes on:**
- **`check`'s warnings**, said for the scene: that Claude Code's grey text reads less well at some hours (every theme
  has that one, cozydev's own too), that a pale thing stands out against the sky beside it, and any other warning,
  said for the scene.
- **Files left out:** what lies in the theme's folder without being listed in `manifest.json` (notes, an older source,
  pictures) stays on the computer. Ask whether any of it should have been shared; a source the theme needs is listed
  in the manifest.

## 5. What the file holds

Say it before anything is opened, so they know what they are about to share:

- the theme's own files, as they wrote them, comments and all;
- the scene as cozydev draws it;
- what cozydev's checks noticed;

No path, no user name and no picture is in it, and the theme's sources are left as they were. The file lies at
`share/<id>.share.json` in the work folder.

Say too that the issue is public: anyone can open the file on it and read all of this, and it stays there whatever
cozydev answers. Then ask whether to open the form (for a theme shared before, go to its issue instead, as step 1
says).

## 6. `share --open`, and their own steps

```sh
cozydev-theme share Themes/<name> --open
```

It goes through the same steps again, a few seconds, writes the same file anew, opens the form "Share a theme" on GitHub in their browser and shows the file in the
Finder. Say that before you run it. Then the steps are theirs, and you say them:

1. **Sign in to GitHub** if the page asks. An account is needed to share. Without one they can make one at github.com
   and come back: the file waits in `share/`, and nothing has been sent.
2. **The title:** after `Theme: `, which stands there already, the theme's title.
3. **The file:** drag `<id>.share.json` from the Finder into the box "Drop the .share.json file here", and wait until
   its link stands in the box.
4. **The two boxes:** tick them if they are true: that they made the theme themselves and it draws no one else's
   characters, pictures or brands, and that it may come with cozydev under MIT, with their name.
5. **Create**, the green button under the boxes.

If the browser does not open, the tool's message gives the form's address to open by hand. If GitHub says the page is
not found, they may not be signed in: a page GitHub keeps private looks missing to someone signed out, so they sign in
and open the address again. If it is still not found, cozydev's repository is not open to them yet: nothing was sent,
and the file waits in `share/`.

## 7. Afterwards

The issue's page is where cozydev answers; GitHub tells them there, and by e-mail if their account is set to. Say
so, and that it may take a while.

If cozydev asks for changes: make them in rounds as before, run `cozydev-theme share Themes/<name>` again, and they drop
the new file in a comment on the same issue, not a new one. If it takes the theme, it comes with a coming version of
cozydev under Community; once they have that version, the copy under their own themes no longer shows in the menu,
since the one that ships has its name. From then on their changes show in the studio window, and a new version reaches
the menu only by sharing it again, in a comment on the same issue (adding it to their own themes is refused for a name
cozydev ships). A theme they want taken out again is taken out on their word, asked for on the
issue.
