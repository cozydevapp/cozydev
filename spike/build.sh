#!/bin/sh
# Builds the throwaway spike from scratch into spike/build/ (git-ignored):
# Zig 0.17.0 (the official binary, checksum checked), Ghostty v1.4.0 from the
# official tag with spike/patches/*.patch applied, its GhosttyKit.xcframework,
# then `scene` and `host`.
# Needs Xcode with its license accepted and the Metal Toolchain
# (`xcodebuild -downloadComponent MetalToolchain`).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
out="$here/build"
mkdir -p "$out"
cd "$out"

zig_sum=b607e9b9234790a008116ae5bdb71c6243b84b9fb42a53a9e70fde41c06c536a
if [ ! -x zig/zig ]; then
  curl -sL https://ziglang.org/download/0.17.0/zig-aarch64-macos-0.17.0.tar.xz -o zig.tar.xz
  echo "$zig_sum  zig.tar.xz" | shasum -a 256 -c -
  mkdir -p zig && tar xf zig.tar.xz -C zig --strip-components 1
fi

[ -d ghostty ] || git clone --depth 1 --branch v1.4.0 https://github.com/ghostty-org/ghostty.git
kit=ghostty/macos/GhosttyKit.xcframework/macos-arm64

# cozydev's own patches, in order, on a clean tree. GhosttyKit is rebuilt
# whenever the set of patches differs from the one it was built with.
stamp=$(cat "$here"/patches/*.patch 2>/dev/null | shasum -a 256 | cut -d' ' -f1)
if [ "$(cat patches.stamp 2>/dev/null)" != "$stamp" ]; then
  git -C ghostty checkout -- .
  for p in "$here"/patches/*.patch; do
    [ -f "$p" ] || continue
    git -C ghostty apply --check "$p"
    git -C ghostty apply "$p"
  done
  rm -f "$kit/libghostty-internal.a"
fi

if [ ! -f "$kit/libghostty-internal.a" ]; then
  (cd ghostty && PATH="$out/zig:$PATH" zig build -Demit-xcframework=true -Dxcframework-target=native -Demit-macos-app=false -Doptimize=ReleaseFast)
  echo "$stamp" > patches.stamp
fi

cp "$here/scene.metal" "$out/scene.metal"
swiftc -O "$here/scene.swift" -o scene
swiftc -O "$here/host.swift" -I "$kit/Headers" -L "$kit" -lghostty-internal -lc++ \
  -framework AppKit -framework Metal -framework QuartzCore -framework CoreText -framework CoreGraphics \
  -framework IOSurface -framework Carbon -framework UniformTypeIdentifiers -o host
echo "built: $out/scene and $out/host (run: $out/host --scale 4 [--night])"
