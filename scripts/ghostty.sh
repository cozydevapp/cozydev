#!/bin/sh
# Builds the pinned, patched GhosttyKit into build/ghostty/ (git-ignored):
#   build/zig/zig                      Zig, the official binary, checksum checked
#   build/ghostty/src/                 Ghostty at GHOSTTY_COMMIT with ghostty/patches/*.patch applied
#   build/ghostty/GhosttyKit.xcframework
#   build/ghostty/share/               terminfo and ghostty/{shell-integration,themes}
# It rebuilds only when the stamp (the SHA-256 of VERSION, all patches and this
# script) changes. The kit is built without Ghostty's crash reporter (-Dsentry=false).
# `ghostty.sh --stale` builds nothing: it exits 1, saying so, when the kit in
# build/ghostty was not built from today's VERSION, patches and script, and 0
# when it was. bundle.sh asks it first.
# Needs Xcode with its license accepted and the Metal Toolchain
# (`xcodebuild -downloadComponent MetalToolchain`).
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
. "$root/ghostty/VERSION"
out="$root/build"
gh="$out/ghostty"

stamp=$(cat "$root/ghostty/VERSION" "$root/scripts/ghostty.sh" "$root"/ghostty/patches/*.patch | shasum -a 256 | cut -d' ' -f1)
up_to_date() {
  [ "$(cat "$gh/stamp" 2>/dev/null)" = "$stamp" ] && [ -d "$gh/GhosttyKit.xcframework" ] && [ -d "$gh/share" ]
}

case "${1:-}" in
  "") ;;
  --stale)
    if up_to_date; then exit 0; fi
    echo "GhosttyKit in $gh was not built from today's ghostty/VERSION, patches and scripts/ghostty.sh; run scripts/ghostty.sh" >&2
    exit 1 ;;
  *) echo "usage: $0 [--stale]" >&2; exit 2 ;;
esac

mkdir -p "$out" "$gh"

# Zig.
if [ ! -x "$out/zig/zig" ] || [ "$("$out/zig/zig" version)" != "$ZIG_VERSION" ]; then
  rm -rf "$out/zig"
  curl -fsSL "https://ziglang.org/download/$ZIG_VERSION/zig-aarch64-macos-$ZIG_VERSION.tar.xz" -o "$out/zig.tar.xz"
  echo "$ZIG_SHA256  $out/zig.tar.xz" | shasum -a 256 -c -
  mkdir -p "$out/zig" && tar xf "$out/zig.tar.xz" -C "$out/zig" --strip-components 1
fi

if up_to_date; then
  echo "GhosttyKit is up to date ($GHOSTTY_TAG)"
  exit 0
fi

# Source: the mirror first, upstream when the mirror lacks the tag. Either way
# the commit must be the pinned one.
rm -rf "$gh/src" "$gh/stamp"
if ! git -c advice.detachedHead=false clone -q --depth 1 --branch "$GHOSTTY_TAG" "$GHOSTTY_MIRROR" "$gh/src" 2>/dev/null; then
  echo "warning: $GHOSTTY_MIRROR has no $GHOSTTY_TAG; fetching from $GHOSTTY_UPSTREAM" >&2
  rm -rf "$gh/src"
  git -c advice.detachedHead=false clone -q --depth 1 --branch "$GHOSTTY_TAG" "$GHOSTTY_UPSTREAM" "$gh/src"
fi
actual=$(git -C "$gh/src" rev-parse HEAD)
if [ "$actual" != "$GHOSTTY_COMMIT" ]; then
  echo "error: $GHOSTTY_TAG is $actual, expected $GHOSTTY_COMMIT" >&2
  exit 1
fi

for p in "$root"/ghostty/patches/*.patch; do
  [ -f "$p" ] || continue
  git -C "$gh/src" apply --check "$p"
  git -C "$gh/src" apply "$p"
done

(cd "$gh/src" && PATH="$out/zig:$PATH" zig build -Demit-xcframework=true -Dxcframework-target=native -Demit-macos-app=false -Doptimize=ReleaseFast -Dsentry=false)

rm -rf "$gh/GhosttyKit.xcframework" "$gh/share"
cp -R "$gh/src/macos/GhosttyKit.xcframework" "$gh/GhosttyKit.xcframework"
mkdir -p "$gh/share/ghostty"
cp -R "$gh/src/zig-out/share/terminfo" "$gh/share/terminfo"
cp -R "$gh/src/zig-out/share/ghostty/shell-integration" "$gh/share/ghostty/shell-integration"
cp -R "$gh/src/zig-out/share/ghostty/themes" "$gh/share/ghostty/themes"
echo "$stamp" > "$gh/stamp"
echo "built: $gh/GhosttyKit.xcframework"
