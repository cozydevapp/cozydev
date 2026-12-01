#!/bin/sh
# What each readable variant costs while Claude-like text streams: the host's
# and WindowServer's GPU ms/s and CPU %, from docs/research/calib/measure.py (in the private notes),
# three rounds with A0 interleaved (A0, X, A0, Y, ... per round), medians.
#
#   spike/readability/cost.sh [variant ...]   (default: those run.sh passed)
#
# Run it on a quiet machine: no Chrome, solar-clawd's sky hidden, nothing
# else drawing. Needs run.sh to have run (variants.txt, numbers.txt).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
spike=$(dirname "$here")
root=$(dirname "$spike")
out="$spike/build/readability"
rounds=3

if [ $# -gt 0 ]; then names="$*"; else names=$(awk '$1 == "PASS" {print $2}' "$out/verdict.txt"); fi

flags() { # the host flags for a variant, over the day preset
  if [ "$1" = "G-min" ]; then
    dim=$(awk -F'\t' '$1 == "min_alpha" && $2 ~ /scene-day/ {print $3}' "$out/numbers.txt")
    echo "--dim $dim --extra $out/G-min.ghostty"
  else
    dim=$(awk -F'|' -v n="$1" '$1 == n {print $3}' "$out/variants.txt")
    echo "--dim $dim --extra $out/$1.ghostty"
  fi
}

measure() { # variant name: one line "name host_gpu host_cpu ws_gpu ws_cpu"
  # The host quits after 13 s with a shot: 3 s to settle and 8 s measured.
  python3 -I "$root/docs/research/calib/measure.py" "$spike/build/host" --preset day $(flags "$1") \
    --cmd "python3 $spike/stream.py 40" --shot "$out/cost-$1.png" --after 13 |
    awk -v n="$1" '/host / {hg=$(NF-1); hc=$(NF-4)} /WindowServer/ {wg=$(NF-1); wc=$(NF-4)} END {print n, hg, hc, wg, wc}'
}

: > "$out/cost-runs.txt"
for r in $(seq $rounds); do
  for n in $names; do
    measure A0 >> "$out/cost-runs.txt"
    [ "$n" = "A0" ] || measure "$n" >> "$out/cost-runs.txt"
  done
done

echo "variant  host GPU ms/s  host CPU %  WindowServer GPU ms/s  WindowServer CPU %   (median of runs; M1 Pro, macOS 27.0)"
for n in A0 $names; do
  [ "$n" = "A0" ] && [ "$names" != "${names#A0}" ] && continue
  awk -v n="$n" '$1 == n' "$out/cost-runs.txt" | python3 -I -c '
import statistics, sys
rows = [l.split() for l in sys.stdin if l.strip()]
cols = list(zip(*[[float(x) for x in r[1:]] for r in rows]))
print(rows[0][0].ljust(8), "  ".join(f"{statistics.median(c):10.1f}" for c in cols), f"   n={len(rows)}")'
done
