#!/bin/sh
# Moves cozydev's Ghostty patches to a new Ghostty tag: ghostty-rebase.sh <new-tag>
# Works in build/ghostty/rebase/. The patches are first applied as commits on the
# commit they were made against (ghostty/VERSION), and those commits are then
# rebased onto the new tag. Applying them straight onto the new tag with
# `git am -3` does not work: a later patch is made against files as the earlier
# patches left them, and those files exist only on the old commit, so git stops
# with "could not build fake ancestor" and leaves nothing to resolve.
# It never pushes; putting the new tag on the mirror and editing VERSION is a
# separate step.
set -eu
[ $# -eq 1 ] || { echo "usage: $0 <new-tag>" >&2; exit 2; }
new=$1
root=$(cd "$(dirname "$0")/.." && pwd)
. "$root/ghostty/VERSION"
work="$root/build/ghostty/rebase"
rm -rf "$work"
mkdir -p "$work"
G="git -C $work -c user.name=cozydev -c user.email=cozydev@localhost"

git init -q "$work"
git -C "$work" remote add upstream "$GHOSTTY_UPSTREAM"
git -C "$work" fetch -q --depth 1 upstream "$GHOSTTY_COMMIT"
git -C "$work" fetch -q --depth 1 upstream "refs/tags/$new:refs/tags/$new"
newcommit=$(git -C "$work" rev-parse "refs/tags/$new^{commit}")

git -C "$work" checkout -q -b patches "$GHOSTTY_COMMIT"
for p in "$root"/ghostty/patches/*.patch; do
  [ -f "$p" ] || continue
  if ! $G am -q "$p"; then
    echo "$(basename "$p") no longer applies to $GHOSTTY_TAG ($GHOSTTY_COMMIT), the commit it was made against." >&2
    echo "The patches in ghostty/patches/ and ghostty/VERSION disagree; fix that first." >&2
    exit 1
  fi
done

next="git -C $work format-patch --zero-commit --no-signature --no-numbered -o $root/ghostty/patches $newcommit..HEAD"
if ! $G rebase -q --onto "$newcommit" "$GHOSTTY_COMMIT" patches; then
  echo "" >&2
  echo "a patch conflicts with $new; the conflict markers are in $work." >&2
  echo "Resolve them, git add the files and run git -C $work rebase --continue until it is done." >&2
  echo "Then remove the old patches and write the new ones with" >&2
  echo "  rm $root/ghostty/patches/*.patch" >&2
  echo "  $next" >&2
  echo "or give up with git -C $work rebase --abort." >&2
  exit 1
fi

rm -f "$root"/ghostty/patches/*.patch
$next -q
echo "rebased onto $new."
echo "Next: put $new on the mirror, then in ghostty/VERSION set"
echo "  GHOSTTY_TAG=$new"
echo "  GHOSTTY_COMMIT=$newcommit"
