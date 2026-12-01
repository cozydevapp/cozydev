<p align="center">
  <img src="App/Icon/small-256.png" width="112" alt="cozydev's icon: a small house with a prompt in it">
</p>

<h1 align="center">cozydev</h1>

<p align="center">
  A cozy terminal for your coding agents.<br>
  A small living scene behind the text shows what Claude Code is doing.<br>
  <a href="https://cozydev.io">cozydev.io</a> ·
  <a href="https://github.com/cozydevapp/cozydev/releases/latest/download/cozydev.dmg">Download</a> ·
  <a href="#themes">Themes</a> ·
  <a href="#building">Building</a>
</p>

<p align="center">
  <img src=".github/readme/scene.gif" width="720" alt="The five themes, four seconds each: a lighthouse at dusk, a house by a railway on the sea, a tree house in a forest, a mountain hut with a ski slope, and a lagoon at night with lanterns rising">
</p>

## About

cozydev is a free, open-source terminal for macOS, built on Ghostty and made for running AI coding agents. Behind the
text a small scene (a lighthouse, a lagoon, a mountain hut) follows what your agents are doing, and the sun, the moon
and the weather where you are. The scene lives in a layer of its own, so the rest of your Mac never feels it.

## Install

```
brew install --cask cozydevapp/tap/cozydev
```

Or the [disk image](https://github.com/cozydevapp/cozydev/releases/latest/download/cozydev.dmg). macOS 15 or later on
Apple silicon. cozydev looks for a new version once a day and never installs one without asking.

## Agents

**Claude Code** 2.1.326 or later is followed through its hooks and status line: the scene shows when it works, waits
for you and is done. cozydev writes to `~/.claude/settings.json` only after you say yes. **Codex** and **Gemini CLI**
run in a tab like any program; following them is untried in version 1.

## Themes

Five come with the app, under **cozydev ▸ Themes**. Make your own with Claude Code (**Make Your Own Theme…**), and give
it to everyone with **Share Your Theme…**: see [SHARING.md](Themes/SHARING.md) and the
[community themes](Themes/COMMUNITY.md). A theme ships as baked data; the app never runs its code.

<details>
<summary>What leaves your Mac</summary>

- **Open-Meteo**, for the weather: your place, and a city's name as you type it in the settings.
- **NOAA** and **CelesTrak**, for the aurora and the space station. They are sent no place.
- **updates.cozydev.io**, once a day, for a newer version. Nothing about you or your work is sent.
- **github.com**, when an update is installed, and when **Share Your Theme…** opens it in your browser.

</details>

## Building

Xcode with its licence accepted and the Metal Toolchain (`xcodebuild -downloadComponent MetalToolchain`).

```
scripts/ghostty.sh     # GhosttyKit from the pinned Ghostty, with the Zig it needs
scripts/bundle.sh      # build/cozydev.app
```

MIT, see [LICENSE](LICENSE); Ghostty, Sparkle and quickjs-ng are under their own, in
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Vulnerabilities: [SECURITY.md](SECURITY.md).
