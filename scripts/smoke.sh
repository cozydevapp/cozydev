#!/bin/sh
# First checks that the app binary links no JavaScript engine. Then runs
# build/cozydev.app twice and checks the environment its shell gets:
# once through `open`, which starts it from launchd's clean environment, and
# once by running the binary directly with a misleading environment exported
# (another Ghostty's resources, another terminal's TERM_PROGRAM and a parent
# agent session's markers, which must not reach the terminal). Both
# times the terminal must say it is Ghostty, find xterm-ghostty in
# cozydev's own bundle, and quit on its own when the command ends.
# A third run restores a session written here, and checks that every tab
# starts in its directory, or in the home directory when that is gone.
# A fourth asks for the Program Status Protocol (OSC 7501) from inside the
# terminal and checks that Ghostty answers with a bare `?`, then reports
# itself blocked on a permission.
# Two more look at the scene, Lighthouse from the bundle, through its stats
# (COZYDEV_SCENE_STATS): with `saving full` it must move, with `motion still`
# it must stand still, and neither may say on stderr that the scene did not
# load.
# The bundle's themes folder must hold bundled.json and a scene file for
# every id on it, and its studio the sources of every row without community
# (a shared theme's are not shipped) and of no other. Then each bundled theme is launched the app's own way: a
# fresh state folder whose `theme` file holds the id, and the developer
# switch (COZYDEV_DEV) on, so that the remote's `state` can say which theme
# is shown; it must be that id, never Lighthouse in its place, and stderr may not
# say the scene did not load. A last run picks Deepwood over the remote on a
# fresh state folder and checks that the app shows it, draws it and keeps
# the choice in that folder. A run after it adds a copy of Lighthouse named smoke-own
# over the remote's `theme add` (at a path with a space) and checks that it is
# shown, written byte for byte to the folder's themes/ and kept across a
# restart, and that a file of `{}` and the bundle's Lighthouse are refused. The
# user's own themes folder is listed before and after and must not change.
# The user's own choice
# (~/Library/Application Support/cozydev/theme) is only looked at, never
# written: its modification time must stay as it was, or the file absent.
# The user's own themes folder (.../cozydev/themes) is only listed, before and
# after, and must be the same or still absent. A last run adds an own theme
# over the remote on a state folder of its own, which is the only way smoke
# adds one: opening a file from outside would put the question up.
# The scene runs above keep a state folder with no choice, so they show lighthouse.
# Every run keeps its session in a temp folder (COZYDEV_STATE_DIR), never in
# the user's, and none of them may save one: a --command launch never does.
# The studio the bundle carries is checked next, always with a temp folder
# outside the checkout as the working folder and the bundle's tool named by
# its absolute path: the bundle has the tool, ThemeKit's resources, a stamp
# of 64 hex characters, the skill with share.md, without in-the-repo.md and with every file
# its reading.list names under reading/, every bundled theme's sources, but no
# theme's reference/ and no baked scene file among the sources; Lighthouse's sources
# baked there by the bundle's tool, with the checkout's build folder out of
# its reach, give the bundle's own lighthouse.scene.json byte for byte; its origin
# line names the bundle and the stamp; gates refuses for want of the
# repository, any command refuses inside the checkout, and export refuses
# Lighthouse's name and writes no .cozytheme. `app start --app smoke-studio` starts
# the bundle's own app with the bundle's tool as the tab's player, and leaves
# the person's themes folder and theme file as they were; it is stopped on
# every way out. make-theme.sh says where to get Claude Code when none is
# found, and hands a `claude` on the PATH its one first message. The bundle's
# `studio-folder` makes a work folder in the temp folder and says `made`; its
# .mcp.json names the bundle's tool, whose `mcp`, started in the folder, lists
# look, looks at Lighthouse's first moment with a picture and the bundle's origin
# line, and refuses `../x` with the folder's path; a second run says `current`.
# Make Your Own Theme… is asked for over the remote's `theme make` in a run of
# its own, started directly with the developer switch, a temp state folder, a
# temp work folder (COZYDEV_WORK_DIR) and a stand-in for make-theme.sh
# (COZYDEV_MAKE_THEME_SCRIPT): within 20 s the work folder has its marker and
# the tab's first line has run the stand-in there, with the bundle's
# cozydev-theme on its PATH; a second `theme make` leaves the marker as it was
# and runs the stand-in again; a folder holding the person's own .mcp.json
# and no marker is refused with .mcp.json named on stderr, the file left as
# it was and no tab opened. share-theme.sh hands a stand-in `claude` the share
# message and nothing else, and make-theme.sh still hands it the first one;
# Share Your Theme… is asked for over the remote's `theme share` in a run with
# COZYDEV_WORK_DIR and COZYDEV_SHARE_THEME_SCRIPT, answers `ok theme share`, and
# within 20 s the stand-in has run in the work folder. The real ~/cozydev-themes is listed before and
# after and must be the same, or still absent.
# A run with its own state sets two of the settings window's keys over the
# remote and must leave the person's defaults domain and its XDG_CONFIG_HOME
# as they were; each settings pane is then opened over the remote and `state`
# must still answer. The Look pane opens its preview's terminal in a run whose
# tab runs `sleep`, and `state`'s quitAsks must stay at one.
# When site/src exists, its source is run through site/tools/check.py source (no address at another host, no link
# that leads nowhere).
# Prints `smoke: PASS` or the first failing assertion. Build the bundle first
# with scripts/bundle.sh.
set -u
root=$(cd "$(dirname "$0")/.." && pwd -P)
app="$root/build/cozydev.app"
# An installed cozydev's Contents/MacOS on the PATH would give a tab its cozydev-theme before the bundle's own.
PATH=$(printf '%s' "$PATH" | tr ':' '\n' | grep -v '/cozydev[^/]*\.app/Contents/MacOS$' | paste -sd: -)
export PATH
exe="$app/Contents/MacOS/cozydev"
resources="$app/Contents/Resources/ghostty"

fail() {
  echo "smoke: FAIL: $*"
  exit 1
}

# The word release.sh asks for: the commit smoke passed on, written last on PASS and taken away at the start.
rm -f "$root/build/smoke.passed"

[ -x "$exe" ] || fail "no bundle at $app (run scripts/bundle.sh)"
[ -s "$app/Contents/Resources/themes/lighthouse.scene.json" ] || fail "the bundle has no themes/lighthouse.scene.json (run scripts/bundle.sh)"

# The ids on the bundle's list, one a line; each must have its scene file.
themes="$app/Contents/Resources/themes"
[ -s "$themes/bundled.json" ] || fail "the bundle has no themes/bundled.json (run scripts/bundle.sh)"
ids=$(python3 -I -c 'import json,sys; print("\n".join(str(r["id"]) for r in json.load(open(sys.argv[1]))["themes"]))' "$themes/bundled.json") \
  || fail "the bundle's themes/bundled.json could not be read"
[ -n "$ids" ] || fail "the bundle's themes/bundled.json lists no theme"
for id in $ids; do
  [ -s "$themes/$id.scene.json" ] || fail "the bundle lists the theme $id but has no themes/$id.scene.json"
done
echo "smoke: the bundle holds every theme on its list ($(echo $ids)): ok"

# Only ever read: its modification time, or `absent`.
user_theme="$HOME/Library/Application Support/cozydev/theme"
user_theme_before=$(stat -f '%Fm' "$user_theme" 2>/dev/null || echo absent)
# The user's themes folder: names and modification times, or `absent`.
user_themes="$HOME/Library/Application Support/cozydev/themes"
list_user_themes() {
  if [ -d "$user_themes" ]; then
    ls -lA -D '%s' "$user_themes" 2>/dev/null | sed 1d
  else
    echo absent
  fi
}
user_themes_before=$(list_user_themes)
# The person's work folder, ~/cozydev-themes in the home the app reads (not
# HOME): names and modification times, or `absent`. Only ever listed.
real_work="$(python3 -I -c 'import os, pwd; print(pwd.getpwuid(os.getuid()).pw_dir)')/cozydev-themes"
list_real_work() {
  if [ -e "$real_work" ] || [ -L "$real_work" ]; then
    ls -lA -D '%s' "$real_work" 2>/dev/null | sed 1d
  else
    echo absent
  fi
}
real_work_before=$(list_real_work)

# The app reads baked scene files and never runs theme code, so QuickJS-ng,
# which only ThemeKit and cozydev-theme link, must not be in its binary.
# Ghostty's ghostty_init is a C symbol linked the same way QuickJS-ng's would
# be, so finding it shows nm could see such symbols at all.
symbols=$(nm -gU "$exe") || fail "nm could not read $exe"
echo "$symbols" | grep -q ' _ghostty_init$' || fail "nm lists no _ghostty_init in $exe, so it cannot show the engine is absent"
engine=$(echo "$symbols" | grep -c JS_NewRuntime)
[ "$engine" = 0 ] || fail "the app links a JavaScript engine: nm finds JS_NewRuntime $engine times"
echo "smoke: app links no JavaScript engine: ok"

# GhosttyKit is built without its crash reporter (-Dsentry=false): with it, each
# start writes under ~/.cache/ghostty and a crash leaves a memory dump among
# Ghostty's own. `ghosttycrash` stands only in Ghostty's src/crash/sentry.zig;
# `xterm-ghostty`, Ghostty's terminfo name, shows strings can read the binary.
crash_strings=$(strings -a "$exe") || fail "strings could not read $exe"
printf '%s\n' "$crash_strings" | grep -q 'xterm-ghostty' || fail "strings lists no xterm-ghostty in $exe, so it cannot show the crash reporter is absent"
printf '%s\n' "$crash_strings" | grep -q ghosttycrash && fail "the app carries Ghostty's crash reporter: its strings hold ghosttycrash (rebuild with scripts/ghostty.sh)"
echo "smoke: app carries no crash reporter: ok"

# Nothing of the private word list goes out: not in the bundle, a binary's
# strings included, and not in a tracked file. Without the list, as on a
# machine without the private notes, the guard says so and passes.
words="$root/docs/public-check.words"
# A package signed with a certificate carries a signature the guard leaves unread; an ad hoc one is read whole.
signed=
if codesign -dv "$app" 2>&1 | grep '^TeamIdentifier=' | grep -qv 'not set'; then signed=--signed; fi
"$root/scripts/public-check" tree "$app" $signed --words "$words" || fail "the bundle carries a word of the list"
(cd "$root" && scripts/public-check head --allow-private --words "$words") \
  || fail "a tracked file carries a word of the list"
echo "smoke: bundle and tracked files carry no listed word: ok"

# The site's source passes its own check once it exists (site/tools/check.py source).
if [ -d "$root/site/src" ]; then
  python3 -I "$root/site/tools/check.py" source "$root/site/src" || fail "the site's source fails its check"
  echo "smoke: the site's source: ok"
fi

tmp=$(mktemp -d)
tool="$app/Contents/MacOS/cozydev-theme"
# The studio check's app is stopped on every way out, a failure included,
# before the temp folder goes.
studio_started=""
make_pid=""
cleanup() {
  if [ -n "$studio_started" ]; then
    (cd "$tmp" && "$tool" app stop --app smoke-studio >/dev/null 2>&1)
  fi
  [ -n "$make_pid" ] && kill "$make_pid" 2>/dev/null
  rm -rf "$tmp"
}
trap cleanup EXIT

# --- The studio the bundle carries (the tool, the skill, the themes' sources).
studio="$app/Contents/Resources/studio"
[ -x "$tool" ] || fail "the bundle has no Contents/MacOS/cozydev-theme (run scripts/bundle.sh)"
[ -d "$app/Contents/Resources/cozydev_ThemeKit.bundle" ] || fail "the bundle has no Contents/Resources/cozydev_ThemeKit.bundle"
stamp=$(cat "$studio/stamp" 2>/dev/null)
printf '%s\n' "$stamp" | grep -Eqx '[0-9a-f]{64}' || fail "studio/stamp is not 64 hex characters: '$stamp'"
[ -s "$studio/skill/SKILL.md" ] || fail "the bundle has no studio/skill/SKILL.md"
[ -s "$studio/skill/share.md" ] || fail "the bundle's skill has no share.md, which Share Your Theme… sends Claude Code to"
[ -e "$studio/skill/in-the-repo.md" ] && fail "the bundle's skill has in-the-repo.md, which is the repository's alone"
[ -s "$studio/skill/reading.list" ] || fail "the bundle's skill has no reading.list"
while IFS= read -r path; do
  [ -n "$path" ] || continue
  [ -s "$studio/skill/reading/$(basename "$path")" ] \
    || fail "the bundle's skill names $path on reading.list, but has no reading/$(basename "$path")"
done < "$studio/skill/reading.list"
dots=$(find "$studio/skill" -name '.*' | head -1)
[ -z "$dots" ] || fail "the bundle's skill has a dot file: $dots"
# The studio carries the sources of the rows without "community" and of no
# other: a shared theme ships its scene file alone. Every scene file on the
# list was asked for above.
studio_ids=$(python3 -I -c 'import json,sys; print("\n".join(str(r["id"]) for r in json.load(open(sys.argv[1]))["themes"] if r.get("community") is not True))' "$themes/bundled.json") \
  || fail "the bundle's themes/bundled.json could not be read"
for id in $studio_ids; do
  [ -s "$studio/Themes/$id/manifest.json" ] || fail "the bundle has no studio/Themes/$id/manifest.json"
done
for folder in "$studio/Themes"/*; do
  [ -e "$folder" ] || continue
  name=$(basename "$folder")
  printf '%s\n' "$studio_ids" | grep -Fqx -- "$name" \
    || fail "the bundle's studio carries Themes/$name, which is no row without community on its list"
done
echo "smoke: the studio carries the sources of the list's rows without community ($(echo $studio_ids)) and no other: ok"
refs=$(find "$studio/Themes" -name reference | head -1)
[ -z "$refs" ] || fail "the bundle carries a theme's reference folder: $refs"
baked=$(find "$studio/Themes" -name '*.scene.json' | head -1)
[ -z "$baked" ] || fail "the bundle carries a baked scene file among the sources: $baked"
echo "smoke: the bundle carries the tool, the skill and the themes' sources under stamp ${stamp%"${stamp#????????????}"}: ok"

# The bundle's tool bakes Lighthouse as the repository did. The checkout's build
# folder is closed to it, so that nothing of the build's, cozy.js above all,
# can stand in for what the bundle carries.
work="$tmp/studio work"
mkdir -p "$work"
cp -R "$studio/Themes/lighthouse" "$work/lighthouse"
(cd "$work" && sandbox-exec -p "(version 1)(allow default)(deny file-read* (subpath \"$root/.build\"))" \
  "$tool" bake lighthouse > "$tmp/studio-bake.out" 2>&1) \
  || fail "the bundle's tool could not bake lighthouse: $(tail -3 "$tmp/studio-bake.out")"
cmp -s "$work/lighthouse/lighthouse.scene.json" "$themes/lighthouse.scene.json" \
  || fail "the bundle's tool baked a lighthouse.scene.json that is not the bundle's own"
echo "smoke: the bundle's tool bakes lighthouse as the repository did: ok"

first=$(cd "$work" && "$tool" moments lighthouse 2>&1 | head -1)
case "$first" in
  "engine cozydev @ bundle $(printf '%s' "$stamp" | cut -c1-12)"*) ;;
  *) fail "the bundle's tool's origin line is '$first', not the bundle and its stamp" ;;
esac
echo "smoke: the bundle's tool names the bundle and its stamp: ok"

said=$(cd "$work" && "$tool" gates 2>&1)
status=$?
[ "$status" = 1 ] || fail "the bundle's gates exited $status, not 1"
case "$said" in
  *"needs cozydev's repository"*) ;;
  *) fail "the bundle's gates did not say it needs the repository: $said" ;;
esac
said=$(cd "$root" && "$tool" moments lighthouse 2>&1)
status=$?
[ "$status" = 1 ] || fail "the bundle's tool in the checkout exited $status, not 1"
case "$said" in
  *scripts/theme*) ;;
  *) fail "the bundle's tool in the checkout did not name scripts/theme: $said" ;;
esac
echo "smoke: the bundle's tool refuses gates and the checkout: ok"

said=$(cd "$work" && "$tool" export lighthouse 2>&1)
status=$?
[ "$status" = 1 ] || fail "the bundle's export of lighthouse exited $status, not 1"
case "$said" in
  *"a theme cozydev ships"*) ;;
  *) fail "the bundle's export of Lighthouse did not say the name is a bundled theme's: $said" ;;
esac
written=$(find "$work" -name '*.cozytheme' | head -1)
[ -z "$written" ] || fail "the bundle's refused export wrote $written"
echo "smoke: the bundle's export refuses a bundled theme's name: ok"

# The studio window: the bundle's own app on the temp copy of Lighthouse, under a
# name of smoke's own. The person's themes folder and theme file are looked
# at before and after, never written.
studio_themes_before=$(list_user_themes)
studio_theme_before=$(stat -f '%Fm' "$user_theme" 2>/dev/null || echo absent)
studio_started=yes
(cd "$work" && "$tool" app start lighthouse --app smoke-studio > "$tmp/studio-start.out" 2>&1) \
  || fail "the bundle's app start failed: $(tail -3 "$tmp/studio-start.out")"
said=$(cd "$work" && "$tool" remote --app smoke-studio state 2>&1)
case "$said" in
  ok*) ;;
  *) fail "the studio app's remote state answered '$said', not ok" ;;
esac
record="/private/tmp/cozydev-$(id -u)/smoke-studio/app.json"
binary=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["binary"])' "$record" 2>/dev/null)
[ "$binary" = "$app/Contents/MacOS/cozydev" ] || fail "the studio app runs '$binary', not the bundle's own"
ticks=0
until pgrep -f "^$tool player " >/dev/null; do
  ticks=$((ticks + 1))
  [ "$ticks" -gt 50 ] && fail "no cozydev-theme player of the bundle's tool runs in the studio app"
  sleep 0.2
done
(cd "$work" && "$tool" app stop --app smoke-studio > "$tmp/studio-stop.out" 2>&1) \
  || fail "the bundle's app stop failed: $(tail -3 "$tmp/studio-stop.out")"
studio_started=""
[ "$(list_user_themes)" = "$studio_themes_before" ] || fail "the studio app changed the person's themes folder $user_themes"
[ "$(stat -f '%Fm' "$user_theme" 2>/dev/null || echo absent)" = "$studio_theme_before" ] \
  || fail "the studio app changed the person's $user_theme"
echo "smoke: the bundle's tool starts the bundle's own app and leaves the person's state alone: ok"

# make-theme.sh with no Claude Code to be found, then with a stand-in first
# on the PATH that prints its first argument.
home="$tmp/make-home"
mkdir -p "$home" "$tmp/make-bin"
said=$(env -i PATH=/usr/bin:/bin HOME="$home" /bin/sh "$studio/make-theme.sh" 2>&1)
status=$?
[ "$status" = 0 ] || fail "make-theme.sh without Claude Code exited $status, not 0"
[ "$said" = "cozydev: Claude Code was not found. Get it at https://claude.com/claude-code, then choose Make Your Own Theme… again." ] \
  || fail "make-theme.sh without Claude Code said '$said'"
printf '#!/bin/sh\nprintf "%%s\\n" "$1"\n' > "$tmp/make-bin/claude"
chmod 755 "$tmp/make-bin/claude"
# In a folder whose server Claude Code has not been let use yet, one line first
# says which answer the studio needs (its own question defaults to without);
# once the folder's settings name the server, the line is not said again.
first=$(mktemp -d "$tmp/make-first.XXXXXX")
said=$(cd "$first" && env -i PATH="$tmp/make-bin:/usr/bin:/bin" HOME="$home" "$studio/make-theme.sh" 2>&1)
[ "$said" = "cozydev: Claude Code will ask whether to use this folder's MCP server cozydev-theme; choose \"Use this MCP server\", the studio works through it.
Use the cozydev-theme skill. I want to make my own cozydev theme." ] \
  || fail "make-theme.sh in a new folder said '$said', not the server's line and then the first message"
# A folder where it was turned down gets a line on how to turn it on: Claude
# Code does not ask again, and without it the studio does nothing.
mkdir -p "$first/.claude"
printf '{\n  "disabledMcpjsonServers": [\n    "cozydev-theme"\n  ]\n}\n' > "$first/.claude/settings.local.json"
said=$(cd "$first" && env -i PATH="$tmp/make-bin:/usr/bin:/bin" HOME="$home" "$studio/make-theme.sh" 2>&1)
[ "$said" = "cozydev: this folder's MCP server cozydev-theme was turned down, and the studio works through it; type /mcp in Claude Code and enable cozydev-theme.
Use the cozydev-theme skill. I want to make my own cozydev theme." ] \
  || fail "make-theme.sh in a folder that turned the server down said '$said', not how to turn it on"
printf '{\n  "enabledMcpjsonServers": [\n    "cozydev-theme"\n  ]\n}\n' > "$first/.claude/settings.local.json"
said=$(cd "$first" && env -i PATH="$tmp/make-bin:/usr/bin:/bin" HOME="$home" "$studio/make-theme.sh" 2>&1)
[ "$said" = "Use the cozydev-theme skill. I want to make my own cozydev theme." ] \
  || fail "make-theme.sh handed claude '$said', not the first message"
echo "smoke: make-theme.sh finds Claude Code or says where to get it: ok"
# share-theme.sh runs make-theme.sh beside it with `share`: the stand-in is handed
# the share message and nothing else, and the line for no Claude Code says which
# row to choose again.
said=$(cd "$first" && env -i PATH="$tmp/make-bin:/usr/bin:/bin" HOME="$home" "$studio/share-theme.sh" 2>&1)
[ "$said" = "Use the cozydev-theme skill, its share.md. I want to share one of my themes with cozydev." ] \
  || fail "share-theme.sh handed claude '$said', not the share message"
said=$(env -i PATH=/usr/bin:/bin HOME="$home" "$studio/share-theme.sh" 2>&1)
[ "$said" = "cozydev: Claude Code was not found. Get it at https://claude.com/claude-code, then choose Share Your Theme… again." ] \
  || fail "share-theme.sh without Claude Code said '$said'"
echo "smoke: share-theme.sh hands Claude Code the share message: ok"

# The work folder, made by the bundle's tool in a temp folder by the same
# prepare the app calls. Its .mcp.json's server is started in it as Claude
# Code would start it, and is asked for its tools, a look at Lighthouse's first
# moment and a look outside the folder.
workdir="$tmp/work folder"
said=$(cd "$tmp" && "$tool" studio-folder "$workdir" 2>&1)
[ "$said" = made ] || fail "the bundle's studio-folder said '$said', not made"
server=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["mcpServers"]["cozydev-theme"]["command"])' "$workdir/.mcp.json" 2>&1)
[ "$server" = "$tool" ] || fail "the work folder's .mcp.json names '$server', not the bundle's tool"
said=$(cd "$workdir" && env -u CLAUDE_PROJECT_DIR python3 -I - "$workdir" "$(cd "$workdir" && pwd -P)" <<'EOF' 2>&1
import json, subprocess, sys
folder, real = sys.argv[1], sys.argv[2]
server = json.load(open(folder + "/.mcp.json"))["mcpServers"]["cozydev-theme"]
first = json.load(open(folder + "/Themes/lighthouse/moments.json"))["moments"][0]["name"]
child = subprocess.Popen([server["command"]] + server["args"], cwd=folder, stdin=subprocess.PIPE,
                         stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
def ask(id, method, params):
    child.stdin.write(json.dumps({"jsonrpc": "2.0", "id": id, "method": method, "params": params}) + "\n")
    child.stdin.flush()
    while True:
        line = child.stdout.readline()
        if not line:
            sys.exit("the server ended before it answered " + method)
        answer = json.loads(line)
        if answer.get("id") == id:
            return answer
ask(1, "initialize", {"protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "smoke", "version": "1"}})
child.stdin.write(json.dumps({"jsonrpc": "2.0", "method": "notifications/initialized"}) + "\n")
names = [t["name"] for t in ask(2, "tools/list", {})["result"]["tools"]]
if "look" not in names:
    sys.exit("tools/list has no look: %s" % names)
looked = ask(3, "tools/call", {"name": "look", "arguments": {"scene": "Themes/lighthouse", "moment": first}})["result"]
kinds = [c["type"] for c in looked["content"]]
text = "".join(c.get("text", "") for c in looked["content"])
if looked.get("isError") or "image" not in kinds:
    sys.exit("look at Themes/lighthouse %s gave no picture: %s" % (first, text[:300]))
if not text.startswith("engine cozydev @ bundle "):
    sys.exit("look's origin line is not the bundle's: %s" % text[:120])
outside = ask(4, "tools/call", {"name": "look", "arguments": {"scene": "../x", "moment": first}})["result"]
text = "".join(c.get("text", "") for c in outside["content"])
if outside.get("isError") is not True or (folder not in text and real not in text):
    sys.exit("look at ../x was not refused with the folder's path: %s" % text[:300])
child.stdin.close()
child.wait(timeout=10)
print("served")
EOF
)
[ "$said" = served ] || fail "the work folder's server: $said"
said=$(cd "$tmp" && "$tool" studio-folder "$workdir" 2>&1)
[ "$said" = current ] || fail "the bundle's second studio-folder said '$said', not current"
echo "smoke: the bundle's tool makes a work folder whose server looks at lighthouse and keeps to the folder: ok"

# Waits up to 30 s for a process to end. A hang kills the process and every
# cozydev started from this bundle, then fails loudly.
wait_for() {
  pid=$1
  label=$2
  ticks=0
  while kill -0 "$pid" 2>/dev/null; do
    ticks=$((ticks + 1))
    if [ "$ticks" -gt 300 ]; then
      kill "$pid" 2>/dev/null
      pkill -f "$exe" 2>/dev/null
      fail "$label did not quit within 30 s"
    fi
    sleep 0.1
  done
  wait "$pid"
}

# The remote, as `cozydev-theme remote` speaks it: one line out and one line
# back, on remote.sock in the app's state folder. Prints the reply, or
# nothing when nothing answers.
cat > "$tmp/remote.py" <<'EOF'
import socket, sys

try:
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(5)
    s.connect(sys.argv[1])
    s.sendall((sys.argv[2] + "\n").encode())
    reply = b""
    while not reply.endswith(b"\n"):
        chunk = s.recv(65536)
        if not chunk:
            break
        reply += chunk
    sys.stdout.write(reply.decode(errors="replace").strip())
except OSError:
    pass
EOF
remote() {
  python3 -I "$tmp/remote.py" "$1/remote.sock" "$2"
}

# Make Your Own Theme…, asked for over the remote's `theme make`, in a run of
# its own: the binary started directly with the developer switch, a temp
# state folder, a temp work folder (COZYDEV_WORK_DIR) and a stand-in for the
# bundle's make-theme.sh (COZYDEV_MAKE_THEME_SCRIPT), so neither the real
# ~/cozydev-themes nor Claude Code is touched. Every tab runs /bin/sh, which
# reads the tab's first line as a shell reads what is typed; the stand-in
# writes its working folder and the cozydev-theme its PATH finds.
make_dir="$tmp/make"
make_work="$tmp/work"
make_started="$tmp/started"
mkdir -p "$make_dir"
cat > "$tmp/stand-in.sh" <<EOF
#!/bin/sh
{ pwd -P; command -v cozydev-theme; } >> "$make_started"
EOF
chmod +x "$tmp/stand-in.sh"
(
  unset COZYDEV_THEME COZYDEV_THEME_FADE COZYDEV_SHOT
  export COZYDEV_STATE_DIR="$make_dir" COZYDEV_DEV=1 COZYDEV_WORLD=offline
  export COZYDEV_WORK_DIR="$make_work" COZYDEV_MAKE_THEME_SCRIPT="$tmp/stand-in.sh"
  exec "$exe" --quit-after-last-window-closed=true --command=/bin/sh 2> "$make_dir.err"
) &
make_pid=$!
ticks=0
until [ "$(remote "$make_dir" state | cut -c1-3)" = "ok " ]; do
  ticks=$((ticks + 1))
  [ "$ticks" -gt 100 ] && fail "make your own theme: the app's remote did not answer within 20 s: $(tail -3 "$make_dir.err")"
  sleep 0.2
done
# The stand-in's lines so far, and a wait of up to 20 s for $1 of them.
started_lines() {
  if [ -f "$make_started" ]; then wc -l < "$make_started" | tr -d ' '; else echo 0; fi
}
wait_started() {
  ticks=0
  until [ "$(started_lines)" -ge "$1" ]; do
    ticks=$((ticks + 1))
    [ "$ticks" -gt 100 ] && return 1
    sleep 0.2
  done
}
reply=$(remote "$make_dir" "theme make")
[ "$reply" = "ok theme make" ] || fail "make your own theme: theme make answered '$reply', not 'ok theme make'"
wait_started 2 || fail "make your own theme: the tab's stand-in did not run within 20 s: $(tail -3 "$make_dir.err")"
[ -f "$make_work/.cozydev-studio.json" ] || fail "make your own theme: the work folder has no marker"
expected="$(cd "$make_work" && pwd -P)
$tool"
[ "$(cat "$make_started")" = "$expected" ] \
  || fail "make your own theme: the stand-in wrote '$(cat "$make_started" | tr '\n' ' ')', not the work folder and the bundle's tool"
echo "smoke: theme make sets up the work folder and its tab runs the script there with the bundle's tool: ok"
marked=$(stat -f '%Fm' "$make_work/.cozydev-studio.json")
reply=$(remote "$make_dir" "theme make")
[ "$reply" = "ok theme make" ] || fail "make your own theme: the second theme make answered '$reply'"
wait_started 4 || fail "make your own theme: the second tab's stand-in did not run within 20 s"
[ "$(stat -f '%Fm' "$make_work/.cozydev-studio.json")" = "$marked" ] \
  || fail "make your own theme: a second theme make wrote the marker again"
[ "$(sed -n 3,4p "$make_started")" = "$expected" ] || fail "make your own theme: the second stand-in ran elsewhere"
echo "smoke: a second theme make writes nothing and opens another tab: ok"
# A folder whose .mcp.json is the person's and whose record is lost: the app's
# other files are taken away too, so the person's file is what stands in the way.
rm -rf "$make_work/.claude" "$make_work/.agents" "$make_work/Themes" "$make_work/.cozydev-studio.json"
printf '{"mcpServers":{}}\n' > "$make_work/.mcp.json"
cp "$make_work/.mcp.json" "$tmp/theirs.json"
reply=$(remote "$make_dir" "theme make")
[ "$reply" = "ok theme make" ] || fail "make your own theme: the third theme make answered '$reply'"
ticks=0
until grep -q '\.mcp\.json' "$make_dir.err"; do
  ticks=$((ticks + 1))
  [ "$ticks" -gt 100 ] && fail "make your own theme: the app's stderr does not name .mcp.json: $(tail -3 "$make_dir.err")"
  sleep 0.2
done
sleep 2
[ "$(started_lines)" = 4 ] || fail "make your own theme: the stand-in ran though the folder was refused"
cmp -s "$make_work/.mcp.json" "$tmp/theirs.json" || fail "make your own theme: the person's .mcp.json was changed"
[ -e "$make_work/.cozydev-studio.json" ] && fail "make your own theme: a refused folder was given a marker"
echo "smoke: a person's own .mcp.json is a refusal that names it, and no tab is opened: ok"
kill "$make_pid" 2>/dev/null
{ wait_for "$make_pid" "make your own theme"; } 2>/dev/null
make_pid=""

# Share Your Theme…, over `theme share`, in a run of its own with the same seams
# (COZYDEV_WORK_DIR and COZYDEV_SHARE_THEME_SCRIPT).
share_dir="$tmp/share"
share_work="$tmp/share-work"
make_started="$tmp/share-started"
mkdir -p "$share_dir"
cat > "$tmp/share-stand-in.sh" <<EOF
#!/bin/sh
pwd -P >> "$make_started"
EOF
chmod +x "$tmp/share-stand-in.sh"
(
  unset COZYDEV_THEME COZYDEV_THEME_FADE COZYDEV_SHOT
  export COZYDEV_STATE_DIR="$share_dir" COZYDEV_DEV=1 COZYDEV_WORLD=offline
  export COZYDEV_WORK_DIR="$share_work" COZYDEV_SHARE_THEME_SCRIPT="$tmp/share-stand-in.sh"
  exec "$exe" --quit-after-last-window-closed=true --command=/bin/sh 2> "$share_dir.err"
) &
make_pid=$!
ticks=0
until [ "$(remote "$share_dir" state | cut -c1-3)" = "ok " ]; do
  ticks=$((ticks + 1))
  [ "$ticks" -gt 100 ] && fail "share your theme: the app's remote did not answer within 20 s: $(tail -3 "$share_dir.err")"
  sleep 0.2
done
reply=$(remote "$share_dir" "theme share")
[ "$reply" = "ok theme share" ] || fail "share your theme: theme share answered '$reply', not 'ok theme share'"
wait_started 1 || fail "share your theme: the tab's stand-in did not run within 20 s: $(tail -3 "$share_dir.err")"
[ "$(cat "$make_started")" = "$(cd "$share_work" && pwd -P)" ] \
  || fail "share your theme: the stand-in ran in '$(cat "$make_started")', not the work folder"
echo "smoke: theme share opens a tab that runs its script in the work folder: ok"
kill "$make_pid" 2>/dev/null
{ wait_for "$make_pid" "share your theme"; } 2>/dev/null
make_pid=""
[ "$(list_real_work)" = "$real_work_before" ] || fail "make your own theme: the real $real_work changed"
echo "smoke: the real ~/cozydev-themes is untouched: ok"

# The command each run gives its terminal: the environment, and whether the
# terminfo entry resolves. It ends within milliseconds, and on macOS Ghostty
# takes any exit faster than abnormal-command-exit-runtime (250 ms) for a
# failure and keeps the terminal open to show it, so each run sets that to 0.
command_for() {
  echo "/bin/sh -c 'env > $1; infocmp xterm-ghostty >/dev/null 2>&1 && echo TERMINFO_OK >> $1'"
}

check() {
  out=$1
  label=$2
  [ -s "$out" ] || fail "$label: the shell wrote no environment to $out"
  for line in \
    "TERM=xterm-ghostty" \
    "TERM_PROGRAM=ghostty" \
    "COLORTERM=truecolor" \
    "GHOSTTY_RESOURCES_DIR=$resources" \
    "TERMINFO_OK"; do
    grep -qxF "$line" "$out" || fail "$label: expected the line '$line', got: $(grep -E '^(TERM|TERM_PROGRAM|COLORTERM|GHOSTTY_RESOURCES_DIR|TERMINFO)=' "$out" | tr '\n' ' ')"
  done
}

state="$tmp/state"
mkdir -p "$state"

# Through launchd.
out_open="$tmp/open.env"
open -n -W --env "COZYDEV_STATE_DIR=$state" "$app" --args \
  --quit-after-last-window-closed=true \
  --abnormal-command-exit-runtime=0 \
  "--command=$(command_for "$out_open")" &
wait_for $! "open"
check "$out_open" "open"

# Directly, with a misleading environment.
out_direct="$tmp/direct.env"
(
  export GHOSTTY_RESOURCES_DIR=/Applications/Ghostty.app/Contents/Resources/ghostty
  export TERM_PROGRAM=Apple_Terminal
  export CLAUDECODE=1 CLAUDE_CODE_CHILD_SESSION=1 GIT_EDITOR=true GHOSTTY_SURFACE_ID=0x1
  export COZYDEV_STATE_DIR="$state"
  exec "$exe" \
    --quit-after-last-window-closed=true \
    --abnormal-command-exit-runtime=0 \
    "--command=$(command_for "$out_direct")"
) &
wait_for $! "direct"
check "$out_direct" "direct"
# Ghostty sets a GHOSTTY_SURFACE_ID of its own per terminal, so the planted
# values are what must be absent, not the names.
for line in CLAUDECODE=1 CLAUDE_CODE_CHILD_SESSION=1 GIT_EDITOR=true GHOSTTY_SURFACE_ID=0x1; do
  grep -qxF "$line" "$out_direct" && fail "direct: the parent's $line reached the terminal"
done

[ -e "$state/session.json" ] && fail "a --command launch saved a session in $state"

# Restored: two windows with three tabs, one of them in a directory that is
# gone. The command runs in every restored terminal and writes where it
# started. The launch must leave the session file as it was.
restore="$tmp/restore"
mkdir -p "$restore" "$tmp/a" "$tmp/b"
cat > "$restore/session.json" <<EOF
{"version": 1, "windows": [
  {"selectedIndex": 1, "tabs": [
    {"title": "a", "pwd": "$tmp/a"},
    {"title": "gone", "customName": "named", "pwd": "$tmp/gone"}]},
  {"selectedIndex": 0, "tabs": [
    {"title": "b", "pwd": "$tmp/b"}]}]}
EOF
before=$(cksum < "$restore/session.json")
out_restore="$tmp/restore.pwd"
(
  export COZYDEV_STATE_DIR="$restore"
  exec "$exe" \
    --quit-after-last-window-closed=true \
    --abnormal-command-exit-runtime=0 \
    "--command=/bin/sh -c 'pwd -P >> $out_restore'"
) &
wait_for $! "restore"
expected=$(for d in "$tmp/a" "$tmp/b" "$HOME"; do (cd "$d" && pwd -P); done | sort)
got=$(sort "$out_restore" 2>/dev/null)
[ "$got" = "$expected" ] || fail "restore: expected the tabs to start in $(echo $expected), got: $(echo $got)"
[ "$(cksum < "$restore/session.json")" = "$before" ] || fail "restore: a --command launch changed the session file"

# Program status: the command puts its terminal in raw mode, sends the
# support query, waits up to 2 s for the reply and writes it to a file, then
# reports `blocked` with kind `permission` and stays a second so the report
# reaches the app before the terminal closes.
cat > "$tmp/status.py" <<'EOF'
import os, select, sys, termios, time, tty

fd = os.open("/dev/tty", os.O_RDWR)
saved = termios.tcgetattr(fd)
tty.setraw(fd)
try:
    os.write(fd, b"\x1b]7501;?\x1b\\")
    reply = b""
    deadline = time.monotonic() + 2
    while not reply.endswith(b"\x1b\\"):
        left = deadline - time.monotonic()
        if left <= 0 or not select.select([fd], [], [], left)[0]:
            break
        reply += os.read(fd, 256)
    with open(sys.argv[1], "wb") as f:
        f.write(reply)
    os.write(fd, b"\x1b]7501;state=blocked:kind=permission:app=smoke\x1b\\")
    # The app writes COZYDEV_AGENT_STATS on each change. The tab's report is
    # dropped when this program ends, so the file is copied while it runs.
    stats = os.environ.get("COZYDEV_AGENT_STATS")
    deadline = time.monotonic() + 3
    while stats and time.monotonic() < deadline:
        try:
            text = open(stats).read()
        except OSError:
            text = ""
        if '"asking"' in text:
            with open(sys.argv[2], "w") as f:
                f.write(text)
            break
        time.sleep(0.1)
finally:
    termios.tcsetattr(fd, termios.TCSADRAIN, saved)
EOF
out_status="$tmp/status.reply"
(
  export COZYDEV_STATE_DIR="$state"
  export COZYDEV_AGENT_STATS="$tmp/agent-stats.live"
  exec "$exe" \
    --quit-after-last-window-closed=true \
    --abnormal-command-exit-runtime=0 \
    "--command=/usr/bin/python3 -I $tmp/status.py $out_status $tmp/agent-stats.json"
) &
wait_for $! "status"
printf '\033]7501;?\033\\' > "$tmp/status.expected"
cmp -s "$out_status" "$tmp/status.expected" \
  || fail "status: expected the reply ESC ] 7501 ; ? ESC \\, got: $(od -c "$out_status" 2>/dev/null | head -2 | tr -s ' ' | tr '\n' ' ')"
echo "smoke: program status query answered: ok"
# The same run wrote the agent stats (COZYDEV_AGENT_STATS) and the child
# copied them once the report showed: the tab is `asking` with its app.
grep -q '"dot":"asking"' "$tmp/agent-stats.json" 2>/dev/null \
  && grep -q '"waiting":"asking"' "$tmp/agent-stats.json" \
  && grep -q '"app":"smoke"' "$tmp/agent-stats.json" \
  || fail "agent stats: expected the tab asking for app smoke, got: $(cat "$tmp/agent-stats.json" 2>/dev/null)"
echo "smoke: agent stats show the tab asking: ok"

# The scene, through launchd: each run takes a shot after 4 s, which quits
# the app, and writes one stats line per second meanwhile. The setting comes
# first after --args, as `-key value` in the argument domain, so that it
# never touches the user's own defaults.
scene_run() {
  name=$1
  shift
  open -n -W \
    --stderr "$tmp/$name.err" \
    --env "COZYDEV_STATE_DIR=$state" \
    --env "COZYDEV_SCENE_STATS=$tmp/$name.jsonl" \
    --env "COZYDEV_SHOT=$tmp/$name.png" \
    --env "COZYDEV_SHOT_AFTER=4" \
    --env "COZYDEV_WORLD=offline" \
    "$app" --args "$@" "--command=/bin/sh -c 'sleep 30'" &
  wait_for $! "scene $name"
  if grep -q "no scene" "$tmp/$name.err" 2>/dev/null; then
    fail "scene $name: $(grep "no scene" "$tmp/$name.err" | head -1)"
  fi
  [ -s "$tmp/$name.jsonl" ] || fail "scene $name: the scene wrote no stats"
}

# Prints the run's summary from scripts/scenestats.py, the lines after the
# first `skip` seconds, and fails unless the Python test on it holds.
scene_expect() {
  name=$1
  skip=$2
  test=$3
  python3 -I "$root/scripts/scenestats.py" "$tmp/$name.jsonl" --skip "$skip" | sed "s/^/smoke: scene $name: /"
  python3 -I -c "
import sys
sys.path.insert(0, sys.argv[1])
from scenestats import summarize
s = summarize(sys.argv[2], skip=float(sys.argv[3]))
sys.exit(0 if $test else 1)" "$root/scripts" "$tmp/$name.jsonl" "$skip" \
    || fail "scene $name: expected $test after the first $skip s"
}

# In `saving full` and `motion full` the scene moves whatever the focus and
# the power. Lighthouse redraws only the layers that changed. Since its stars twinkle
# every tick and the sea runs at cadence 1 (Checkpoint C), it draws 24 frames
# a second by day and by night (Task 27 measured 24 on 2026-11-07). The check
# asks only that some second holds at least 10, so that it proves the scene
# moves at the link's rate for what changes without tying smoke to Lighthouse's own
# cadences: a theme whose fastest layer runs at cadence 2 draws 12 and still
# passes, and the link's rate itself is FrameSchedule's tests' to pin (ruling
# R37). `motion full` keeps Reduce Motion or a stored
# `motion` from making it still. It stands still after 20 minutes without input, which no script can
# give, so that is checked first; it also stands still on a Mac that is
# seriously warm or in Low Power Mode, and the summary's motion says so.
idle=$(ioreg -c IOHIDSystem | awk '/HIDIdleTime/ { print int($NF / 1000000000); exit }')
[ "${idle:-0}" -lt 1170 ] || fail "scene full: the Mac has had no input for $((idle / 60)) min, and \`full\` stands still after 20; touch a key and run it again"
scene_run full -saving full -motion full
scene_expect full 0 "s['frames_max'] >= 10"

# In `motion still` the scene is one still image, drawn once when the window
# shows and then once a minute: after the first second there is at most
# that one frame.
scene_run still -motion still
scene_expect still 1 "s['seconds'] > 0 and set(s['motions']) == {'still'} and s['frames_total'] <= 1"

[ -e "$state/session.json" ] && fail "a scene run saved a session in $state"

# The theme the app on the state folder $1 says it shows: state's `theme`,
# or nothing when it names none or does not answer.
shown_theme() {
  remote "$1" state | python3 -I -c '
import json, sys
line = sys.stdin.read()
try:
    print((json.loads(line[3:]).get("theme") or "") if line.startswith("ok ") else "")
except ValueError:
    print("")'
}

# Starts the binary on the state folder $1 with the developer switch on and
# the world offline, the other arguments exported as NAME=value, and its
# stderr in $1.err. The tab sleeps, so the app runs until it is stopped.
# Sets dev_pid. No COZYDEV_THEME of the caller's reaches it.
dev_start() {
  dir=$1
  shift
  (
    unset COZYDEV_THEME COZYDEV_THEME_FADE COZYDEV_SHOT
    export COZYDEV_STATE_DIR="$dir" COZYDEV_DEV=1 COZYDEV_WORLD=offline
    for setting in "$@"; do export "$setting"; done
    exec "$exe" -saving full -motion full \
      --quit-after-last-window-closed=true \
      --abnormal-command-exit-runtime=0 \
      "--command=/bin/sh -c 'sleep 120'" 2> "$dir.err"
  ) &
  dev_pid=$!
}

# Stops the app dev_start started and waits for it to end. The shell's note
# that the job was terminated is what was asked for, so it is not shown.
dev_stop() {
  kill "$dev_pid" 2>/dev/null
  { wait_for "$dev_pid" "$1"; } 2>/dev/null
}

# Waits up to $3 s for the app on the state folder $1 to say it shows the
# theme $2; otherwise stops it and fails with what it said last.
expect_theme() {
  ticks=0
  last=""
  while [ "$ticks" -lt $(($3 * 5)) ]; do
    last=$(shown_theme "$1")
    [ "$last" = "$2" ] && return 0
    ticks=$((ticks + 1))
    sleep 0.2
  done
  dev_stop "$4"
  fail "$4: expected state to say the theme $2 within $3 s, got '$last'"
}

# Each bundled theme as a launch finds it stored. A run that ignored the
# stored choice would say lighthouse.
for id in $ids; do
  dir="$tmp/t-$id"
  mkdir -p "$dir"
  printf '%s\n' "$id" > "$dir/theme"
  dev_start "$dir"
  expect_theme "$dir" "$id" 20 "theme $id"
  dev_stop "theme $id"
  if grep -q "no scene" "$dir.err" 2>/dev/null; then
    fail "theme $id: $(grep "no scene" "$dir.err" | head -1)"
  fi
  echo "smoke: theme $id shown from a stored choice: ok"
done

# A switch, drawn: Deepwood picked over the remote on a fresh state folder.
# Frames count only from the stats lines written after state says Deepwood,
# so a line of Lighthouse's from before the pick never counts.
dir="$tmp/switch"
mkdir -p "$dir"
dev_start "$dir" "COZYDEV_SCENE_STATS=$tmp/switch.jsonl"
expect_theme "$dir" lighthouse 20 "switch"
reply=$(remote "$dir" "theme deepwood")
case "$reply" in
  ok*) ;;
  *) dev_stop "switch"; fail "switch: expected the remote's theme Deepwood to answer ok, got '$reply'" ;;
esac
expect_theme "$dir" deepwood 5 "switch"
# No stats file yet means no line came before the pick.
seen=0
[ -f "$tmp/switch.jsonl" ] && seen=$(wc -l < "$tmp/switch.jsonl")
drawn=""
ticks=0
while [ "$ticks" -lt 25 ] && [ -z "$drawn" ]; do
  drawn=$(python3 -I -c '
import json, sys
lines = open(sys.argv[1]).read().splitlines()[int(sys.argv[2]):]
print("yes" if any(json.loads(l).get("frames", 0) > 0 for l in lines if l.strip()) else "")' "$tmp/switch.jsonl" "$seen" 2>/dev/null)
  ticks=$((ticks + 1))
  sleep 0.2
done
dev_stop "switch"
[ -n "$drawn" ] || fail "switch: no stats line written after state said deepwood says frames were drawn"
grep -q "no scene" "$dir.err" 2>/dev/null && fail "switch: $(grep "no scene" "$dir.err" | head -1)"
[ "$(tr -d '[:space:]' < "$dir/theme" 2>/dev/null)" = deepwood ] \
  || fail "switch: expected the state folder's theme file to hold deepwood, got '$(cat "$dir/theme" 2>/dev/null)'"
echo "smoke: a switch to deepwood is shown, drawn and kept: ok"

# An own theme, added over the remote: a copy of Lighthouse under the name smoke-own,
# lying at a path with a space. The name is replaced as bytes, never through a
# JSON round trip, so the folder's copy must equal the file byte for byte.
dir="$tmp/own"
mkdir -p "$dir" "$tmp/with space"
own_file="$tmp/with space/smoke-own.scene.json"
python3 -I -c '
import sys
data = open(sys.argv[1], "rb").read()
assert data.count(b"\"name\":\"lighthouse\"") == 1, "lighthouse.scene.json does not hold one \"name\":\"lighthouse\""
open(sys.argv[2], "wb").write(data.replace(b"\"name\":\"lighthouse\"", b"\"name\":\"smoke-own\""))' \
  "$themes/lighthouse.scene.json" "$own_file" || fail "own theme: could not make the copy of lighthouse named smoke-own"
dev_start "$dir"
expect_theme "$dir" lighthouse 20 "own theme"
reply=$(remote "$dir" "theme add $own_file")
case "$reply" in
  "ok theme add smoke-own") ;;
  *) dev_stop "own theme"; fail "own theme: expected the remote's theme add to answer 'ok theme add smoke-own', got '$reply'" ;;
esac
expect_theme "$dir" smoke-own 5 "own theme"
remote "$dir" state | grep -q '"own":true' \
  || { dev_stop "own theme"; fail "own theme: expected state to say own:true, got '$(remote "$dir" state)'"; }
cmp -s "$own_file" "$dir/themes/smoke-own.cozytheme" \
  || { dev_stop "own theme"; fail "own theme: the folder's smoke-own.cozytheme is not the file's bytes"; }
[ "$(tr -d '[:space:]' < "$dir/theme" 2>/dev/null)" = smoke-own ] \
  || { dev_stop "own theme"; fail "own theme: expected the state folder's theme file to hold smoke-own, got '$(cat "$dir/theme" 2>/dev/null)'"; }
echo "smoke: an own theme is added over the remote, shown and kept: ok"
dev_stop "own theme"

# Stopped and started on the same folder, the choice is still the own theme.
dev_start "$dir"
expect_theme "$dir" smoke-own 20 "own theme again"
echo '{}' > "$tmp/empty.scene.json"
reply=$(remote "$dir" "theme add $tmp/empty.scene.json")
case "$reply" in
  error*) ;;
  *) dev_stop "own theme again"; fail "own theme: expected theme add of {} to answer error, got '$reply'" ;;
esac
reply=$(remote "$dir" "theme add $themes/lighthouse.scene.json")
case "$reply" in
  error*lighthouse*) ;;
  *) dev_stop "own theme again"; fail "own theme: expected theme add of the bundle's Lighthouse to answer an error naming Lighthouse, got '$reply'" ;;
esac
count=$(ls "$dir/themes" | wc -l | tr -d ' ')
dev_stop "own theme again"
[ "$count" = 1 ] || fail "own theme: expected the themes folder to hold one file after two refusals, found $count"
grep -q "no scene" "$dir.err" 2>/dev/null && fail "own theme: $(grep "no scene" "$dir.err" | head -1)"
echo "smoke: an own theme comes back at the next launch and two refusals add nothing: ok"

# A run with its own state writes nothing of the person's: the settings
# window's keys are read from the person's defaults domain before and after a
# run that sets two of them over the remote, and no config file may appear
# under that run's XDG_CONFIG_HOME. A missing key is noted as missing.
settings_domain=io.cozydev.cozydev
settings_keys="motion saving tabLook tabRowGlass textColumns sceneGap agentNotifications latitude longitude place city claudeHooksOffer contextMeterOffer lookText lookDim lookAccent lookBlue lookDone lookWarning lookError lookPlan lookAccept lookAdded lookRemoved lookSkyDawn lookSkyDay lookSkyDusk lookSkyNight lookShadowDawn lookShadowDay lookShadowDusk lookShadowNight lookPart"
read_settings_keys() {
  for key in $settings_keys; do
    value=$(defaults read "$settings_domain" "$key" 2>/dev/null) || value="(missing)"
    printf '%s=%s\n' "$key" "$value"
  done
}
keys_before=$(read_settings_keys)
dir="$tmp/own-state"
mkdir -p "$dir" "$tmp/xdg"
dev_start "$dir" "XDG_CONFIG_HOME=$tmp/xdg"
expect_theme "$dir" lighthouse 20 "own state"
for word in "setting tabLook clear" "setting textColumns 80" "setting lookAccent #ff8800" "setting lookShadowNight 0.5"; do
  reply=$(remote "$dir" "$word")
  case "$reply" in
    ok*) ;;
    *) dev_stop "own state"; fail "own state: expected '$word' to answer ok, got '$reply'" ;;
  esac
done
dev_stop "own state"
sleep 1
keys_after=$(read_settings_keys)
[ "$keys_after" = "$keys_before" ] \
  || fail "own state: a run with its own state changed the person's settings (before: $(echo $keys_before), after: $(echo $keys_after))"
made=$(find "$tmp/xdg" -mindepth 1 | head -1)
[ -z "$made" ] || fail "own state: the run made $made under its XDG_CONFIG_HOME"
echo "smoke: a run with its own state writes nothing of the person's settings or config: ok"

# Every pane of the settings window opens, and the app still answers after.
dir="$tmp/panes"
mkdir -p "$dir"
dev_start "$dir"
expect_theme "$dir" lighthouse 20 "panes"
for pane in scene text look tabs claude; do
  reply=$(remote "$dir" "settings $pane")
  case "$reply" in
    ok*) ;;
    *) dev_stop "panes"; fail "panes: expected 'settings $pane' to answer ok, got '$reply'" ;;
  esac
done
reply=$(remote "$dir" state)
dev_stop "panes"
case "$reply" in
  ok*) ;;
  *) fail "panes: state answered '$reply' after the last pane, not ok" ;;
esac
echo "smoke: every settings pane opens and the app answers after: ok"

# A preview's terminal does not hold up quitting: the Look pane, shown over
# the remote, opens one, and `state`'s quitAsks is the same number with it
# open as before. The tab runs `sleep`, so that number is one both times,
# never none.
dir="$tmp/preview"
mkdir -p "$dir"
quit_asks() {
  remote "$1" state | python3 -I -c 'import json, sys
line = sys.stdin.read()
print(json.loads(line[3:]).get("quitAsks", "none") if line.startswith("ok ") else "no state")'
}
dev_start "$dir"
expect_theme "$dir" lighthouse 20 "preview"
ticks=0
until [ "$(quit_asks "$dir")" = 1 ]; do
  ticks=$((ticks + 1))
  [ "$ticks" -gt 50 ] && { last=$(quit_asks "$dir"); dev_stop "preview"; fail "preview: quitAsks was '$last' with the tab's sleep running, not 1"; }
  sleep 0.2
done
reply=$(remote "$dir" "settings look")
case "$reply" in
  "ok settings look window "*) ;;
  *) dev_stop "preview"; fail "preview: expected 'settings look' to answer with its window, got '$reply'" ;;
esac
# The child is given a moment to start, as a tab's would be counted once it runs.
sleep 2
after=$(quit_asks "$dir")
dev_stop "preview"
[ "$after" = 1 ] || fail "preview: quitAsks went from 1 to $after with the Look pane's preview open"
echo "smoke: a preview's terminal does not hold up quitting: ok"

# The update mark follows the remote, and folds. `update available 9.9.9`
# lights it: at the run's 960 pt it stands in its full form. Its rest widths
# are 106 pt full ("Update 9.9.9") and 75 compact ("Update"), and one tab
# keeps its 260 pt beside the full form only from about 630 pt; at 520 the
# full form would narrow the tab, and the compact one still leaves it more
# than its 100, so the mark folds. `update off` puts it out of state and row.
dir="$tmp/mark"
mkdir -p "$dir"
mark_state() {
  remote "$1" state | python3 -I -c 'import json, sys
line = sys.stdin.read()
if not line.startswith("ok "):
    print("no state")
else:
    state = json.loads(line[3:])
    print(state.get("update") or "none", ",".join(str(w.get("mark") or "none") for w in state["windows"]) or "no window")'
}
dev_start "$dir"
expect_theme "$dir" lighthouse 20 "mark"
reply=$(remote "$dir" "update available 9.9.9")
[ "$reply" = "ok update available 9.9.9" ] || { dev_stop "mark"; fail "mark: expected 'ok update available 9.9.9', got '$reply'"; }
got=$(mark_state "$dir")
[ "$got" = "available 9.9.9 full" ] || { dev_stop "mark"; fail "mark: at 960 pt expected 'available 9.9.9 full', got '$got'"; }
reply=$(remote "$dir" "size 520x400")
case "$reply" in
  ok*) ;;
  *) dev_stop "mark"; fail "mark: expected 'size 520x400' to answer ok, got '$reply'" ;;
esac
# The row is laid out again with the window's frame; given a moment, as a resize by hand is.
ticks=0
until got=$(mark_state "$dir"); [ "$got" = "available 9.9.9 compact" ] || [ "$ticks" -ge 10 ]; do
  ticks=$((ticks + 1))
  sleep 0.2
done
[ "$got" = "available 9.9.9 compact" ] || { dev_stop "mark"; fail "mark: at 520 pt expected 'available 9.9.9 compact', got '$got'"; }
remote "$dir" "update off" > /dev/null
got=$(mark_state "$dir")
dev_stop "mark"
[ "$got" = "none none" ] || fail "mark: after update off expected no update and no mark, got '$got'"
echo "smoke: the update mark follows the remote and folds in a narrow window: ok"

user_theme_after=$(stat -f '%Fm' "$user_theme" 2>/dev/null || echo absent)
[ "$user_theme_after" = "$user_theme_before" ] \
  || fail "the user's own $user_theme changed during smoke (it was $user_theme_before, now $user_theme_after)"
echo "smoke: the user's own theme choice is untouched: ok"
[ "$(list_user_themes)" = "$user_themes_before" ] \
  || fail "the user's own themes folder $user_themes changed during smoke"
echo "smoke: the user's own themes folder is untouched: ok"

# The word is given only for a package bundled from this very commit with a clean tree; release.sh trusts it.
head=$(git -C "$root" rev-parse HEAD)
if [ "$(cat "$root/build/bundle.commit" 2>/dev/null)" = "$head" ]; then
  echo "$head" > "$root/build/smoke.passed" || fail "the commit smoke passed on could not be written"
else
  echo "smoke: PASS, but not for release: the package was not bundled from a clean $head (run scripts/bundle.sh again)"
  exit 0
fi
echo "smoke: PASS"
