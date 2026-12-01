#!/bin/sh
# Moves the vendored QuickJS-ng in Sources/CQuickJS to a release tag of
# github.com/quickjs-ng/quickjs: `scripts/quickjs-update.sh v0.18.0`, or to a
# commit of its master, when the fixes a release lacks are on master only:
# `scripts/quickjs-update.sh --commit <40 hex>`.
#
# For a tag it asks GitHub which commit the tag names, downloads the tag's source
# archive and reads the commit the archive was made from; the two must agree.
# For a commit it asks GitHub that master holds it, reads the commit from the archive and checks it is the one
# asked for.
# When Sources/CQuickJS/VERSION already records the same tag, the commit must
# also be the one recorded there, so a tag that was moved upstream is caught
# rather than copied. Then it copies the engine's C files and headers (never
# quickjs-libc, which would give themes files, processes and timers), the
# licence, and writes VERSION with the tag and the commit.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd -P)
dest="$root/Sources/CQuickJS"
repo=quickjs-ng/quickjs

if [ $# -eq 1 ]; then
  mode=tag
  tag=$1
elif [ $# -eq 2 ] && [ "$1" = "--commit" ]; then
  mode=commit
  commit=$2
  printf '%s' "$commit" | grep -Eq '^[0-9a-f]{40}$' || { echo "quickjs-update: --commit takes 40 hex digits" >&2; exit 2; }
else
  echo "usage: scripts/quickjs-update.sh <tag> | --commit <40 hex>" >&2
  exit 2
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

if [ "$mode" = tag ]; then
  # The commit GitHub says the tag names. An annotated tag points at a tag
  # object first, which points at the commit.
  curl -sSfL "https://api.github.com/repos/$repo/git/ref/tags/$tag" -o "$tmp/ref.json"
  read_object() {
    python3 -I -c 'import json, sys; o = json.load(open(sys.argv[1]))["object"]; print(o["type"], o["sha"])' "$1"
  }
  set -- $(read_object "$tmp/ref.json")
  if [ "$1" = "tag" ]; then
    curl -sSfL "https://api.github.com/repos/$repo/git/tags/$2" -o "$tmp/tag.json"
    set -- $(read_object "$tmp/tag.json")
  fi
  [ "$1" = "commit" ] || { echo "quickjs-update: $tag does not name a commit" >&2; exit 1; }
  commit=$2
  what=$tag
  curl -sSfL "https://codeload.github.com/$repo/tar.gz/refs/tags/$tag" -o "$tmp/src.tar.gz"
else
  what=$commit
  # codeload serves any commit of the repository's network, a fork's or an unmerged pull request's too: only a
  # commit that master already holds is taken.
  curl -sSfL "https://api.github.com/repos/$repo/compare/master...$commit" -o "$tmp/compare.json"
  status=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["status"])' "$tmp/compare.json")
  case $status in
    behind|identical) ;;
    *) echo "quickjs-update: $commit is not on $repo's master ($status)" >&2; exit 1 ;;
  esac
  curl -sSfL "https://codeload.github.com/$repo/tar.gz/$commit" -o "$tmp/src.tar.gz"
fi

# The archive, and the commit it says it was made from.
archived=$(gzip -dc "$tmp/src.tar.gz" | git get-tar-commit-id)
[ "$archived" = "$commit" ] || {
  echo "quickjs-update: GitHub says $what is $commit, but the archive was made from $archived" >&2
  exit 1
}

if [ "$mode" = tag ] && [ -f "$dest/VERSION" ] && grep -qxF "tag $tag" "$dest/VERSION"; then
  grep -qxF "commit $commit" "$dest/VERSION" || {
    echo "quickjs-update: $tag is now $commit, but VERSION records $(sed -n 's/^commit //p' "$dest/VERSION")" >&2
    exit 1
  }
fi

mkdir "$tmp/src"
tar -xzf "$tmp/src.tar.gz" -C "$tmp/src" --strip-components 1
src="$tmp/src"

sources="quickjs.c libregexp.c libunicode.c dtoa.c"
headers="cutils.h dtoa.h libregexp.h libregexp-opcode.h libunicode.h libunicode-table.h list.h
  quickjs-atom.h quickjs-opcode.h quickjs-c-atomics.h
  builtin-array-fromasync.h builtin-iterator-zip.h builtin-iterator-zip-keyed.h"
for f in $sources $headers LICENSE quickjs.h; do
  [ -f "$src/$f" ] || { echo "quickjs-update: $what has no $f; update this script's file list" >&2; exit 1; }
done

rm -rf "$dest"
mkdir -p "$dest/include"
for f in $sources $headers LICENSE; do
  cp "$src/$f" "$dest/$f"
done
cp "$src/quickjs.h" "$dest/include/quickjs.h"
if [ "$mode" = tag ]; then
  versionline="tag $tag"
else
  versionline="tag none (on master)"
fi
cat > "$dest/VERSION" <<EOF
$versionline
commit $commit
source https://github.com/$repo
EOF
echo "quickjs-update: Sources/CQuickJS is QuickJS-ng $versionline ($commit)"
