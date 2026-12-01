#!/bin/sh
# Every readability variant over each scene preset, with the recorded Claude
# Code session played back in the spike host, and the contrast numbers for
# each, into spike/build/readability/ (git-ignored), then the contact sheet.
#
#   spike/readability/run.sh [recording]   (default spike/build/cc-session.rec)
#
# Needs spike/build.sh run first, and Screen Recording permission for the
# terminal this runs in.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
spike=$(dirname "$here")
host="$spike/build/host"
rec=${1:-$spike/build/cc-session.rec}
out="$spike/build/readability"
mkdir -p "$out"
srgb='/System/Library/ColorSync/Profiles/sRGB Profile.icc'
ink='#0e1430'
presets="day cloudy night"

# The recording's plain output, for the colour pairs.
/usr/bin/script -q -d -p "$rec" > "$out/session.txt"

shot() { # file name, then host flags (sh has no locals, so not $name)
  shot_file=$1; shift
  "$host" --after 4 --shot "$out/$shot_file.png" "$@"
  sips --matchTo "$srgb" "$out/$shot_file.png" > /dev/null
}

# The scene alone, undimmed: what every variant is measured over.
for p in $presets; do shot "scene-$p" --preset "$p" --no-terminal; done

# The text region in the 2x shot: inside the padding, below the title bar,
# and left of the lighthouse's strip (22 % of the width).
w=$(sips -g pixelWidth "$out/scene-day.png" | awk '/pixelWidth/ {print $2}')
h=$(sips -g pixelHeight "$out/scene-day.png" | awk '/pixelHeight/ {print $2}')
title=$((h - 2 * 820))
region="36,$((title + 28)),$((w * 78 / 100 - 8)),$((h - 28))"

# Pairs on solar-clawd's band (its sky-coloured fields, as the recording of
# 2026-11-04 14:08 has them): cozydev has no band, so they are left out.
band_bg=${BAND_BG:-#5588cc,#88aadd,#ddbbbb,#ddccbb,#8899cc,#8899dd,#ccbbbb,#88aacc,#99aadd,#99bbdd,#aabbdd}
contrast() { python3 -I "$here/contrast.py" "$out/session.txt" --region "$region" --ignore-bg "$band_bg" "$@"; }

# One variant per line: name | Ghostty extra config (\n between lines) | scene dim | window alpha | cell alpha.
# E and T change how text is drawn, which contrast.py does not model: they
# carry B40's and G's numbers, and are judged by eye.
cat > "$out/variants.txt" <<'EOF'
A0|background-opacity = 0|0|0|1
B25|background-opacity = 0.25\nbackground-opacity-cells = true|0|0.25|0.25
B40|background-opacity = 0.40\nbackground-opacity-cells = true|0|0.40|0.40
B55|background-opacity = 0.55\nbackground-opacity-cells = true|0|0.55|0.55
G|background-opacity = 0\nbackground-opacity-cells-alpha = 0.45|0.35|0.35|0.45
E|background-opacity = 0.40\nbackground-opacity-cells = true\nminimum-contrast = 4.9|0|0.40|0.40
T|background-opacity = 0\nbackground-opacity-cells-alpha = 0.45\nfont-thicken = true\nfont-thicken-strength = 128|0.35|0.35|0.45
EOF

: > "$out/numbers.txt"
# A replay of Claude Code's own screen comes out garbled (it redraws by
# cursor moves that assume the live terminal's state), so the shots show a
# specimen instead: every pair the session used, in its own colours and
# text, repeated down the window so each pair lies over sky and sea alike.
contrast --specimen 46 > "$out/specimen.txt"
play="/bin/sh -c 'cat $out/specimen.txt; sleep 60'"
while IFS='|' read -r name extra dim wa ca; do
  printf "$extra\n" > "$out/$name.ghostty"
  for p in $presets; do shot "$name-$p" --preset "$p" --dim "$dim" --extra "$out/$name.ghostty" --cmd "$play"; done
  contrast "$out"/scene-day.png "$out"/scene-cloudy.png "$out"/scene-night.png --variant "$name,$ink,$wa,$ca" | grep -v '^min_alpha' >> "$out/numbers.txt"
done < "$out/variants.txt"

# G-min: G with the least dim that passes, for each preset on its own.
printf 'background-opacity = 0\nbackground-opacity-cells-alpha = 0.45\n' > "$out/G-min.ghostty"
for p in $presets; do
  m=$(contrast "$out/scene-$p.png" | awk '/^min_alpha/ {print $3}')
  [ "$m" = "None" ] && m=0.9
  echo "min_alpha	$out/scene-$p.png	$m" >> "$out/numbers.txt"
  shot "G-min-$p" --preset "$p" --dim "$m" --extra "$out/G-min.ghostty" --cmd "$play"
  contrast "$out/scene-$p.png" --variant "G-min,$ink,$m,0.45" | grep -v '^min_alpha' | grep -v '^PASS\|^FAIL' >> "$out/numbers.txt"
done

python3 -I "$here/sheet.py" "$out" | tee "$out/verdict.txt"
echo "sheet: $out/index.html"
