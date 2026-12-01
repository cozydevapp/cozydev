#!/bin/sh
# Starts a wait by hand, for checking the fireflies' event: run it in a tab,
# then go to another tab or another app before the seconds are up.
#
#   scripts/wait.sh <asking|done> <seconds>
#
# After the seconds it reports from the tab it runs in over OSC 7501, as an
# agent called `wait` would: a question (`blocked` with kind `question`) or a
# finish (`done`), in the body Ghostty's parser reads. `done` exits at once
# and stays until you have looked at the tab. `asking` waits for Enter, since
# the shell's next prompt ends a blocked report, then sends `clear` and exits.
set -eu

usage() {
  echo "usage: scripts/wait.sh <asking|done> <seconds>" >&2
  exit 2
}

[ $# -eq 2 ] || usage
case "$1" in
  asking) body="state=blocked:kind=question:app=wait" ;;
  done) body="state=done:app=wait" ;;
  *) usage ;;
esac
case "$2" in
  '' | *[!0-9.]* | . | *.*.*) usage ;;
esac

report() {
  printf '\033]7501;%s\033\\' "$1" >/dev/tty
}

sleep "$2"
report "$body"
if [ "$1" = asking ]; then
  # An interrupted wait takes its question back too.
  trap 'report "state=clear"; exit 130' INT TERM
  printf 'wait: asking; press Enter to answer\n'
  read -r _ || true
  report "state=clear"
fi
