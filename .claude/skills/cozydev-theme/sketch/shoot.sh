#!/bin/zsh
# Bakes one vision sketch and shoots its standard frames (../visions.md).
#
#   zsh shoot.sh <out folder> <vision folder> [quick|review|clips|review clips]
#
# The vision's sources are copied to <out>/src/<name>/ with kit.js beside them and baked there, so nothing is written
# into the skill. The frames go to <out>/<name>/: day, dusk-asking, night, night-done, morning, full-day and
# full-dusk-asking as PNGs at 2 px a point. `quick` stops after day.png; `clips` adds day.mp4 and dusk.mp4, four
# seconds at 24 frames a second (ffmpeg). The page's template is put at <out>/index.html once; write
# <out>/visions.js beside it.
#
# `review` shoots the stills and cuts the pictures the review in ../visions.md is answered from, into
# <out>/<name>/review/ (ffmpeg, and Chrome for the text): day-text, dusk-text and night-text (the whole window with
# the terminal's text over it), under-text (what lies behind the text's lower part by day), day-strip-top,
# day-strip-low, dusk-strip-top and dusk-strip-low (the right 260 pt at twice the size), night-strip, and lamp (him
# at the alarm's place at dusk, five times the size). `review clips` goes on to the clips, and any `clips` also cuts
# day-ticks, dusk-ticks (the strip at ticks 0, 1 and 2, side by side) and day-seconds, dusk-seconds (at ticks 0, 31
# and 62: a little over a second apart, so that a loop a second long shows) into review/.
#
# `clips` also shows his walk: the moment `asked` (he is asked at dusk where he idles, two seconds in) run from 1 s
# to 9 s over the part of the scene that holds both his places, into <out>/<name>/walk/: sheet-1.png, twelve cells
# with their ticks, and clip.png, a moving PNG for the page. The moment is written anew at every shoot for a vision
# that has no moments.json of its own (a walk longer than seven seconds, or one that leaves the box round his two
# places, needs its own); one that has must name a moment `asked`.
#
# DAY_AT=2026-07-10T11:00 before the command moves the day frames' hour, for a subject whose top stands where the
# sun is at 15:30, and DUSK_AT=2026-07-10T21:10 the dusk frames', for a lamp the setting sun stands behind; say the
# hour in the figure's caption. The sun's arc runs from 0.56 to 0.95 of the window's width, so by day and at dusk
# it is in the strip of a window 960 wide, and it sets on another thing in a full screen.
#
# Measure the cost when no shoot is running: the frames keep every core busy and the numbers show it.
#
# It needs ffmpeg (the clips and the review's crops), Google Chrome (the review's pictures with the text over them)
# and python3 (the lamp's crop and the walk's moment). The tool is COZYDEV_THEME_TOOL when that is set, else the
# scripts/theme of the checkout of cozydev that holds this skill (the skill's folder three levels down from a
# folder with Package.swift, an executable scripts/theme and Sources/cozydev-theme), which builds first, else the
# cozydev-theme on the PATH. A scripts/theme in the folder it is run from is never run: that folder may be anyone's.
# It finds kit.js and page.html beside itself and works in the folder it is run from.
K="${0:A:h}"
CHECKOUT="${K:h:h:h:h}"
if [[ -n "$COZYDEV_THEME_TOOL" ]]; then TOOL="$COZYDEV_THEME_TOOL"
elif [[ -f "$CHECKOUT/Package.swift" && -x "$CHECKOUT/scripts/theme" && -d "$CHECKOUT/Sources/cozydev-theme" ]]; then
  TOOL="$CHECKOUT/scripts/theme"
else TOOL=cozydev-theme
fi
OUT="${1:A}"
SRC="${2:A}"
T="${SRC:t}"
[[ -n "$1" && -f "$SRC/manifest.json" ]] || { echo "usage: zsh shoot.sh <out folder> <vision folder> [quick|review|clips]"; exit 2; }
mkdir -p "$OUT/src/$T" "$OUT/$T"
cp "$SRC"/*.js "$SRC/manifest.json" "$OUT/src/$T/"
[[ -f "$SRC/moments.json" ]] && cp "$SRC/moments.json" "$OUT/src/$T/"
cp "$K/kit.js" "$OUT/src/$T/kit.js"
[[ -f "$OUT/index.html" ]] || cp "$K/page.html" "$OUT/index.html"
rm -f "$OUT/src/$T/$T.scene.json"
BAKED="$("$TOOL" bake "$OUT/src/$T" 2>&1)"
SCENE="$OUT/src/$T/$T.scene.json"
# A bake that failed says everything it said; one that wrote the scene says its last lines.
[[ -f "$SCENE" ]] || { print -r -- "$BAKED" | grep -v "^\[\|^Build\|^Compiling\|^Linking"; exit 1; }
print -r -- "$BAKED" | tail -2
shot() { "$TOOL" shot "$SCENE" --out "$OUT/$T/$1.png" "${@:2}" 2>&1 | grep -v "^shot: wrote" ; }
DAY=(--at ${DAY_AT:-2026-07-10T15:30} --weather 1,19,3,20)
DUSK=(--at ${DUSK_AT:-2026-07-10T21:40} --weather 1,15,2,20)
NIGHT=(--at 2026-10-26T23:30 --weather 0,4,2,0)
shot day $DAY
[[ "$3" == "quick" ]] && exit 0
shot dusk-asking $DUSK --signals asking
shot night $NIGHT
shot night-done $NIGHT --signals done
shot morning --at 2026-09-20T07:20 --weather 1,9,1,10
shot full-day $DAY --size full
shot full-dusk-asking $DUSK --signals asking --size full
if [[ "$3" == "review" ]]; then
  R="$OUT/$T/review"
  CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
  mkdir -p "$R"
  cut() { ffmpeg -y -loglevel error -i "$1" -vf "$3" "$R/$2.png"; }
  if [[ -x "$CHROME" ]]; then
    for pair in day:day:day dusk-asking:dusk:dusk night:night:night; do
      f=${pair%%:*}; rest=${pair#*:}
      "$CHROME" --headless=new --hide-scrollbars --window-size=960,600 --force-device-scale-factor=2 \
        --screenshot="$R/${rest%%:*}-text.png" "file://$OUT/index.html?frame=$T/$f.png&rim=${rest#*:}&text=full" >/dev/null 2>&1
    done
    cut "$R/day-text.png" under-text "crop=1440:720:0:480"
  else
    echo "review: no Chrome at $CHROME, so no pictures with the text over them"
  fi
  for pair in day:day dusk-asking:dusk; do
    cut "$OUT/$T/${pair%%:*}.png" "${pair#*:}-strip-top" "crop=520:600:1400:0,scale=iw*2:ih*2:flags=neighbor"
    cut "$OUT/$T/${pair%%:*}.png" "${pair#*:}-strip-low" "crop=520:600:1400:600,scale=iw*2:ih*2:flags=neighbor"
  done
  cut "$OUT/$T/night.png" night-strip "crop=520:1200:1400:0"
  # Him at the alarm's place: 83 pt across and 72 tall round his box, from the scene's own numbers.
  LAMP=$(python3 -c "
import json, sys
d = json.load(open(sys.argv[1]))
p = d['places'][d['alarm']['place']]
left = 960 - p['x'] if p.get('fromRight') else p['x']
feet = 600 * (1 - d['horizon']) - p['y']
# A lamp that hangs high: the crop reaches 14 rows over the beam's origin, at four times the size if it is tall.
tall = 72
for L in d['layers']:
    o = d['places'].get((L.get('params') or {}).get('origin', ''))
    if L.get('kind') == 'beam' and o:
        tall = max(tall, int(o['y'] - p['y'] + 24))
tall = min(tall, 140)
x = max(0, min(960 - 83, left - 30)); y = max(0, min(600 - tall, feet - tall + 10))
print('crop=166:%d:%d:%d,scale=iw*%d:ih*%d:flags=neighbor' % (tall * 2, round(x) * 2, round(y) * 2, 5 if tall <= 80 else 4, 5 if tall <= 80 else 4))
" "$SCENE")
  cut "$OUT/$T/dusk-asking.png" lamp "$LAMP"
  echo "review: wrote $R"
  [[ "$4" == "clips" ]] || exit 0
fi
[[ "$3" == "clips" || "$4" == "clips" ]] || exit 0
mkdir -p "$OUT/$T/fd" "$OUT/$T/fk"
for i in $(seq 0 95); do
  tt=$(( 20 + i / 24.0 )); n=$(printf "%03d" $i)
  "$TOOL" shot "$SCENE" --out "$OUT/$T/fd/$n.png" $DAY --time $tt >/dev/null 2>&1
  "$TOOL" shot "$SCENE" --out "$OUT/$T/fk/$n.png" $DUSK --signals asking --time $tt >/dev/null 2>&1
done
ffmpeg -y -loglevel error -framerate 24 -i "$OUT/$T/fd/%03d.png" -c:v libx264 -pix_fmt yuv420p -crf 12 -preset slow "$OUT/$T/day.mp4"
ffmpeg -y -loglevel error -framerate 24 -i "$OUT/$T/fk/%03d.png" -c:v libx264 -pix_fmt yuv420p -crf 12 -preset slow "$OUT/$T/dusk.mp4"
# The strip at three ticks and at three seconds, side by side, for the review's last line.
mkdir -p "$OUT/$T/review"
STRIP="[0]crop=520:1200:1400:0[a];[1]crop=520:1200:1400:0[b];[2]crop=520:1200:1400:0[c];[a][b][c]hstack=inputs=3"
for pair in fd:day fk:dusk; do
  D="$OUT/$T/${pair%%:*}"; N="$OUT/$T/review/${pair#*:}"
  ffmpeg -y -loglevel error -i "$D/000.png" -i "$D/001.png" -i "$D/002.png" -filter_complex "$STRIP" "$N-ticks.png"
  ffmpeg -y -loglevel error -i "$D/000.png" -i "$D/031.png" -i "$D/062.png" -filter_complex "$STRIP" "$N-seconds.png"
done
rm -rf "$OUT/$T/fd" "$OUT/$T/fk"
# His walk from where he idles to the alarm's place.
if [[ ! -f "$SRC/moments.json" ]]; then
  python3 -c "
import json, sys
d = json.load(open(sys.argv[1]))
P = d['places']; a = P[d['routine'][0]['place']]; b = P[d['alarm']['place']]
xs = [a['x'], b['x']]; ys = [a['y'], b['y']]
region = {'fromRight': max(xs) + 40, 'up': max(ys) + 66, 'width': max(xs) - min(xs) + 103, 'height': max(ys) - min(ys) + 86}
if not (a.get('fromRight') and b.get('fromRight')):
    region = 'man'
json.dump({'moments': [{'name': 'asked', 'about': 'asked where he idles, he goes to the alarm and lights it',
  'at': '2026-07-10T21:40', 'weather': '1 2 20', 'steps': [{'at': 2, 'do': 'signal asking'}],
  'watch': {'from': 1, 'to': 9, 'regions': [region]},
  'reads': ['he leaves where he idles and goes the whole way in sight or through a door; the light comes on when he is there']}]},
  open(sys.argv[2], 'w'), indent=1)
" "$SCENE" "$OUT/src/$T/moments.json"
fi
rm -rf "$OUT/$T/walk"
"$TOOL" clip "$OUT/src/$T" --moment asked --out "$OUT/$T/walk" >/dev/null 2>"$OUT/$T/walk.log" \
  && echo "walk: wrote $OUT/$T/walk (clip.png is $(sips -g pixelWidth -g pixelHeight "$OUT/$T/walk/clip.png" | awk '/pixel/ {printf "%s ", $2}')px)" \
  || { echo "walk: clip failed:"; tail -5 "$OUT/$T/walk.log"; }
