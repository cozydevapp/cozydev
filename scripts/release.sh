#!/bin/sh
# Makes a release of cozydev from a clean checkout, a trial version, or a dry run, into build/release/<version>-<build>/:
# the notarized and stapled dmg, the feed with its new entry, the cask, the release notes and Apple's two logs.
#
#   scripts/release.sh                                    a release: Developer ID, notarized, the release channel
#   scripts/release.sh --test --feed-url <url> [--build <n>]
#                                                         a trial version: Developer ID, notarized, the test channel
#                                                         and its key, the feed served from this machine at <url>;
#                                                         --build gives it its build number in place of the file's
#   scripts/release.sh --dry-run                          ad hoc, nothing sent to Apple, the test channel at
#                                                         http://localhost:8000/appcast.xml and its key
#   scripts/release.sh --publish                          builds nothing: puts out the finished release of this
#                                                         commit, after the word `publish` is typed
#   --feed-file <appcast.xml>                             the published feed, read in place of fetching FEED_URL
#
# Every refusal comes before anything is built and before any call to the network, as one line on stderr beginning
# `release:` and exit 1. The values come from App/release.conf; a trial version and a dry run never read the
# published feed. Which mode made a folder and from which commit stand in its files `mode` and `commit`, written
# last, so a folder without them is not finished. Publishing needs COZYDEV_UPDATES_REPO and COZYDEV_TAP_REPO, the
# paths of the clones of the updates repository and of the tap.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd -P)
cd "$root"

refuse() { echo "release: $*" >&2; exit 1; }
say() { echo "release: $*"; }

mode=release
feed_url_given=
build_given=
feed_file=
publish=
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) mode=dry-run ;;
    --test) mode=test ;;
    --feed-url) [ $# -ge 2 ] || refuse "--feed-url needs an address"; feed_url_given=$2; shift ;;
    --build) [ $# -ge 2 ] || refuse "--build needs a number"; build_given=$2; shift ;;
    --feed-file) [ $# -ge 2 ] || refuse "--feed-file needs a file"; feed_file=$2; shift ;;
    --publish) publish=1 ;;
    *) refuse "unknown argument '$1' (see the head of scripts/release.sh)" ;;
  esac
  shift
done
if [ -n "$publish" ] && [ "$mode" != release ]; then refuse "--publish builds nothing and takes no mode"; fi
if [ "$mode" = test ] && [ -z "$feed_url_given" ]; then refuse "--test needs --feed-url <url>, the trial feed's address"; fi
if [ "$mode" != test ] && [ -n "$feed_url_given$build_given" ]; then refuse "--feed-url and --build are for --test alone"; fi
if [ -n "$feed_file" ] && { [ "$mode" != release ] || [ -n "$publish" ]; }; then
  refuse "--feed-file is for a release alone; a dry run, a trial version and --publish read no published feed"
fi
if [ -n "$build_given" ]; then
  printf '%s' "$build_given" | grep -Eq '^[1-9][0-9]*$' || refuse "--build '$build_given' is not a whole number above 0"
fi

# --- The refusals, in this order.
[ -z "$(git status --porcelain)" ] || refuse "the working tree is not clean; commit or remove what git status lists"
head=$(git rev-parse HEAD)

# The dmg's window: the checked-in files, and the name this script gives the volume is the one they were made for.
volname=cozydev
for file in window.json window.dsstore background.tiff; do
  [ -f "App/dmg/$file" ] || refuse "App/dmg/$file is missing; the dmg's window is laid out by the checked-in files in App/dmg"
done
[ "$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["volume"])' App/dmg/window.json 2>/dev/null)" = "$volname" ] \
  || refuse "App/dmg/window.json names another volume than $volname, the one this script makes"

. App/release.conf
[ -z "$build_given" ] || BUILD=$build_given
out="build/release/$VERSION-$BUILD"

if [ -n "$publish" ]; then
  [ -f "$out/mode" ] && [ -f "$out/commit" ] \
    || refuse "$out is not a finished release (no mode and commit in it); run scripts/release.sh first"
  made=$(cat "$out/mode")
  [ "$made" = release ] || refuse "$out was made as $made, not release; only a release is published"
  [ "$(cat "$out/commit")" = "$head" ] \
    || refuse "$out was built from commit $(cat "$out/commit"), not HEAD $head; build this commit first"
fi

if [ -z "$publish" ]; then
  case "$mode" in
    release) needed="PUBLIC_KEY TEAM_ID" ;;
    test) needed="TEST_PUBLIC_KEY TEAM_ID" ;;
    dry-run) needed="TEST_PUBLIC_KEY" ;;
  esac
  for name in $needed; do
    eval "value=\${$name:-}"
    [ -n "$value" ] || refuse "$name is empty in App/release.conf; a $mode needs it"
  done
  [ -n "$FEED_URL" ] || refuse "FEED_URL is empty in App/release.conf"
  notes="App/notes/$VERSION.md"
  [ -s "$notes" ] || refuse "$notes is missing; write the release notes for $VERSION first"

  [ "$(cat build/smoke.passed 2>/dev/null)" = "$head" ] \
    || refuse "scripts/smoke.sh has not passed on HEAD $head; run scripts/bundle.sh on a clean tree and then scripts/smoke.sh"

  # Sparkle's tools, from the package's artifacts: exactly one copy.
  set -- .build/artifacts/*/Sparkle/bin
  [ $# = 1 ] && [ -x "$1/generate_appcast" ] && [ -x "$1/sign_update" ] \
    || refuse "Sparkle's tools are not at exactly one .build/artifacts/*/Sparkle/bin; build first (swift build)"
  tools=$1

  # Every refusal below may ask the network; none above does.
  # The published feed, which a release's build number must rise above. Capped and read only when it holds no
  # document type or entity, before appcast-check parses it.
  published=
  if [ "$mode" = release ]; then
    published=$(mktemp -t cozydev-feed)
    trap 'rm -f "$published"' EXIT
    if [ -n "$feed_file" ]; then
      cp "$feed_file" "$published" || refuse "the feed file $feed_file cannot be read"
    else
      curl -fsS --proto '=https' --max-filesize 1048576 --max-time 60 -o "$published" "$FEED_URL" \
        || refuse "the published feed $FEED_URL could not be fetched"
    fi
    [ "$(wc -c < "$published")" -le 1048576 ] || refuse "the published feed is larger than 1 MB"
    if grep -q -e '<!DOCTYPE' -e '<!ENTITY' "$published"; then
      refuse "the published feed carries a <!DOCTYPE or <!ENTITY; it is not read"
    fi
    highest=$(python3 -I scripts/appcast-check highest "$published") || refuse "the published feed cannot be read"
    [ "$BUILD" -gt "$highest" ] \
      || refuse "BUILD $BUILD in App/release.conf does not rise above $highest, the highest build in the published feed"
  fi

  if [ "$mode" != dry-run ]; then
    identities=$(security find-identity -v -p codesigning | grep -c '"Developer ID Application' || true)
    [ "$identities" = 1 ] \
      || refuse "the keychain holds $identities \"Developer ID Application\" identities, not exactly one"
    xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1 \
      || refuse "no notary profile $NOTARY_PROFILE (xcrun notarytool store-credentials $NOTARY_PROFILE ...)"
  fi
fi

# --- Publishing: builds nothing, and asks for the word first.
if [ -n "$publish" ]; then
  repo=$(printf '%s' "$DOWNLOAD_PREFIX" | sed -n 's#^https://github.com/\([^/]*/[^/]*\)/releases/download$#\1#p')
  [ -n "$repo" ] || refuse "DOWNLOAD_PREFIX in App/release.conf is not https://github.com/<owner>/<repo>/releases/download"
  for clone in "${COZYDEV_UPDATES_REPO:-}" "${COZYDEV_TAP_REPO:-}"; do
    [ -n "$clone" ] || refuse "COZYDEV_UPDATES_REPO and COZYDEV_TAP_REPO must name the clones of the updates repository and the tap"
    case "$clone" in /*) ;; *) refuse "$clone is not an absolute path; COZYDEV_UPDATES_REPO and COZYDEV_TAP_REPO name clones by absolute path" ;; esac
    [ -z "$(git -C "$clone" status --porcelain 2>&1)" ] || refuse "$clone is not a clean git clone"
  done
  command -v gh >/dev/null || refuse "gh is not installed"
  { printf 'release: type publish to put cozydev %s (%s) out where everyone can fetch it: ' "$VERSION" "$BUILD" \
      > /dev/tty; } 2>/dev/null || refuse "publishing asks for the word on a terminal, and there is none"
  read -r word < /dev/tty || word=
  [ "$word" = publish ] || refuse "nothing published"

  done_steps=
  stop() { echo "release: $1 failed; done before it: ${done_steps:-nothing}" >&2; exit 1; }
  gh release create "v$VERSION" "$out/cozydev.dmg" --repo "$repo" --target "$head" --title "cozydev $VERSION" \
    --notes-file "$out/notes.md" || stop "the release"
  done_steps="the release"
  { fetched=$(mktemp -t cozydev-dmg) \
      && curl -fsSL --retry 6 --retry-delay 10 --retry-all-errors -o "$fetched" "$DOWNLOAD_PREFIX/v$VERSION/cozydev.dmg"; } \
    || stop "the anonymous download"
  want=$(shasum -a 256 "$out/cozydev.dmg" | cut -c1-64)
  got=$(shasum -a 256 "$fetched" | cut -c1-64)
  rm -f "$fetched"
  [ "$want" = "$got" ] || stop "the anonymous download (SHA-256 $got, not $want)"
  done_steps="$done_steps, the anonymous download"
  { cp "$out/appcast.xml" "$COZYDEV_UPDATES_REPO/appcast.xml" \
      && git -C "$COZYDEV_UPDATES_REPO" add appcast.xml \
      && git -C "$COZYDEV_UPDATES_REPO" commit -q -m "cozydev $VERSION ($BUILD)" \
      && git -C "$COZYDEV_UPDATES_REPO" push -q; } || stop "the feed"
  done_steps="$done_steps, the feed"
  { mkdir -p "$COZYDEV_TAP_REPO/Casks" \
      && cp "$out/cozydev.rb" "$COZYDEV_TAP_REPO/Casks/cozydev.rb" \
      && git -C "$COZYDEV_TAP_REPO" add Casks/cozydev.rb \
      && git -C "$COZYDEV_TAP_REPO" commit -q -m "cozydev $VERSION" \
      && git -C "$COZYDEV_TAP_REPO" push -q; } || stop "the cask"
  say "published cozydev $VERSION ($BUILD): the release, the anonymous download, the feed and the cask"
  exit 0
fi

# --- The mode's channel, identity, feed and key.
case "$mode" in
  release) channel=release; identity="Developer ID Application"; feed=$FEED_URL; account=$KEY_ACCOUNT
           prefix="$DOWNLOAD_PREFIX/v$VERSION"; team_flags="--team $TEAM_ID --channel release" ;;
  test) channel=test; identity="Developer ID Application"; feed=$feed_url_given; account=$TEST_KEY_ACCOUNT
        prefix=${feed%/*}; team_flags="--team $TEAM_ID" ;;
  dry-run) channel=test; identity=-; feed=http://localhost:8000/appcast.xml; account=$TEST_KEY_ACCOUNT
           prefix=${feed%/*}; team_flags= ;;
esac
minos=$(/usr/libexec/PlistBuddy -c "Print :LSMinimumSystemVersion" App/Info.plist)
case "${minos%%.*}" in
  15) macos=sequoia ;;
  26) macos=tahoe ;;
  *) refuse "LSMinimumSystemVersion $minos in App/Info.plist has no cask name here" ;;
esac

rm -rf "$out"
mkdir -p "$out"
work=$(mktemp -d -t cozydev-release)
mnt="$work/mount"
cleanup() {
  [ -d "$mnt" ] && hdiutil detach -quiet "$mnt" 2>/dev/null || true
  rm -rf "$work"
  [ -z "${published:-}" ] || rm -f "$published"
}
trap cleanup EXIT

# --- The build and its signing.
if [ "$mode" = release ]; then
  COZYDEV_CHANNEL=$channel COZYDEV_SIGN_IDENTITY=$identity scripts/bundle.sh
else
  COZYDEV_CHANNEL=$channel COZYDEV_SIGN_IDENTITY=$identity COZYDEV_TEST_FEED_URL=$feed COZYDEV_BUILD=$BUILD \
    scripts/bundle.sh
fi
app=build/cozydev.app
# shellcheck disable=SC2086
scripts/bundle-check "$app" $team_flags

# --- Notarization: a submission and its log, kept each time; only Accepted goes on, and a log with issues stops the
# script. The caller staples the ticket to what was submitted (the app for its zip). A wait that runs out is said
# with the submission's id and the way to wait for it: notarytool says it on stderr, with exit 124, and an account's
# first submission can take days.
notarize() {
  file=$1; log=$2
  waited=0
  answer=$(xcrun notarytool submit "$file" --keychain-profile "$NOTARY_PROFILE" --wait --timeout 30m \
    --output-format json 2> "$work/notary.err") || waited=$?
  # The answer is the last JSON object on stdout, else on stderr, where a timeout puts it after lines of progress.
  [ -n "$answer" ] || answer=$(cat "$work/notary.err")
  field() {
    printf '%s' "$answer" | python3 -I -c '
import json, sys
found = {}
for line in sys.stdin.read().splitlines():
    try:
        value = json.loads(line)
    except ValueError:
        continue
    if isinstance(value, dict):
        found = value
print(found.get(sys.argv[1], ""))' "$1" 2>/dev/null
  }
  id=$(field id) || id=
  status=$(field status) || status=
  if [ "$waited" = 124 ] && [ -n "$id" ]; then
    refuse "the notary has not finished $file in 30 minutes; it is submission $id. Wait for it with" \
      "xcrun notarytool wait $id --keychain-profile $NOTARY_PROFILE, then run this again"
  fi
  said=$answer
  [ "$answer" = "$(cat "$work/notary.err")" ] || said="$answer $(cat "$work/notary.err")"
  [ -n "$id" ] || refuse "notarytool gave no submission id for $file: $said"
  xcrun notarytool log "$id" --keychain-profile "$NOTARY_PROFILE" "$log" || refuse "notarytool log $id failed"
  [ "$status" = Accepted ] || refuse "$file was not accepted ($status); the log is $log"
  python3 -I -c 'import json,sys; sys.exit(1 if json.load(open(sys.argv[1])).get("issues") else 0)' "$log" \
    || refuse "$file was accepted with issues; the log is $log"
}

if [ "$mode" != dry-run ]; then
  ditto -c -k --keepParent "$app" "$work/app.zip"
  notarize "$work/app.zip" "$out/notary-app.json"
  xcrun stapler staple "$app"
fi

# --- The dmg: the app, a link to /Applications and the checked-in window (its layout and its picture) on HFS+,
# signed with the identity, then notarized as the app was.
stage="$work/stage"
mkdir -p "$stage"
ditto "$app" "$stage/cozydev.app"
ln -s /Applications "$stage/Applications"
cp App/dmg/window.dsstore "$stage/.DS_Store"
cp App/dmg/background.tiff "$stage/$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["background"])' App/dmg/window.json)"
scripts/dmg-check "$stage" --volume-name "$volname"
dmg="$out/cozydev.dmg"
hdiutil create -quiet -volname "$volname" -fs HFS+ -srcfolder "$stage" -format UDZO -ov "$dmg"
hdiutil verify -quiet "$dmg"
if [ "$mode" = dry-run ]; then
  codesign -s - -i io.cozydev.cozydev.dmg "$dmg"
else
  codesign -s "$identity" --timestamp -i io.cozydev.cozydev.dmg "$dmg"
  notarize "$dmg" "$out/notary-dmg.json"
  xcrun stapler staple "$dmg"
fi

# --- The checks of the finished thing, on the app inside the mounted dmg.
mkdir -p "$mnt"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mnt" "$dmg"
inner="$mnt/cozydev.app"
mounted=$(diskutil info "$mnt" | sed -n 's/^ *Volume Name: *//p')
scripts/dmg-check "$mnt" --volume-name "$mounted" || refuse "the dmg's volume is not the checked-in window"
# shellcheck disable=SC2086
scripts/bundle-check "$inner" $team_flags
codesign --verify --deep --strict "$app"
codesign --verify --deep --strict "$inner"
codesign --verify --strict "$dmg"
diff -r build/ghostty/share/ghostty/shell-integration "$inner/Contents/Resources/ghostty/shell-integration" \
  || refuse "the package's shell-integration is not build/ghostty's"
signed=
[ "$mode" = dry-run ] || signed=--signed
scripts/public-check tree "$mnt" $signed --words docs/public-check.words
if [ "$mode" != dry-run ]; then
  syspolicy_check distribution "$app"
  spctl -a -t exec -vv "$inner" 2>&1 | grep -q 'source=Notarized Developer ID' \
    || refuse "spctl does not say the app is Notarized Developer ID"
  spctl -a -t open --context context:primary-signature -vv "$dmg" 2>&1 | grep -q accepted \
    || refuse "spctl does not accept the dmg"
  xcrun stapler validate "$app"
  xcrun stapler validate "$dmg"
fi
hdiutil detach -quiet "$mnt"

# --- What goes with it.
ghostty=$(sed -n 's/^GHOSTTY_TAG=//p' ghostty/VERSION)
sparkle=$(sed -n 's#.*Sparkle/releases/download/\([^/]*\)/.*#\1#p' Package.swift | head -1)
quickjs=$(sed -n 's/^commit //p' Sources/CQuickJS/VERSION)
say "Ghostty $ghostty"
say "Sparkle $sparkle"
if [ "$mode" = dry-run ]; then
  say "quickjs-ng $quickjs (a dry run does not ask GitHub how far master has moved past it)"
else
  source=$(sed -n 's/^source //p' Sources/CQuickJS/VERSION)
  master=$(git ls-remote "$source" refs/heads/master 2>/dev/null | cut -c1-40) || master=
  slug=${source#https://github.com/}
  ahead=$(curl -fsS --max-time 30 "https://api.github.com/repos/$slug/compare/$quickjs...master" 2>/dev/null \
    | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["ahead_by"])' 2>/dev/null) || ahead=
  if [ -z "$master" ] || [ -z "$ahead" ]; then
    say "quickjs-ng $quickjs (the network did not say how far master has moved past it)"
  else
    say "quickjs-ng $quickjs; master is at $master, $ahead commits past it"
  fi
fi

# --- The feed: the stapled dmg with its notes under its name, the published feed for a release so its earlier
# entries stay, one new entry checked, and the feed's own signature verified.
cp "$notes" "$out/notes.md"
cp "$notes" "$out/cozydev.md"
[ -z "$published" ] || cp "$published" "$out/appcast.xml"
"$tools/generate_appcast" --account "$account" --download-url-prefix "$prefix/" --link https://cozydev.io \
  --embed-release-notes --maximum-deltas 0 -o "$out/appcast.xml" "$out"
rm -f "$out/cozydev.md"
scripts/appcast-check entry "$out/appcast.xml" --build "$BUILD" --version "$VERSION" --minos "$minos" \
  --url "$prefix/cozydev.dmg"
"$tools/sign_update" --account "$account" --verify "$out/appcast.xml" \
  || refuse "the feed's own signature does not verify"

# --- The cask, from the version and the dmg's SHA-256.
sha=$(shasum -a 256 "$dmg" | cut -c1-64)
cat > "$out/cozydev.rb" <<EOF
cask "cozydev" do
  version "$VERSION"
  sha256 "$sha"

  url "$DOWNLOAD_PREFIX/v#{version}/cozydev.dmg"
  name "cozydev"
  desc "Terminal for AI coding agents with an animated scene behind the text"
  homepage "https://cozydev.io/"

  livecheck do
    url "$FEED_URL"
    strategy :sparkle, &:short_version
  end

  auto_updates true
  depends_on arch: :arm64
  depends_on macos: :$macos

  app "cozydev.app"

  uninstall quit: "io.cozydev.cozydev"

  zap trash: [
    "~/.local/state/cozydev",
    "~/Library/Application Support/cozydev",
    "~/Library/Caches/io.cozydev.cozydev",
    "~/Library/HTTPStorages/io.cozydev.cozydev",
    "~/Library/Preferences/io.cozydev.cozydev.plist",
    "~/Library/Saved Application State/io.cozydev.cozydev.savedState",
  ]
end
EOF

# --- Last, the folder says what made it, which is what --publish reads.
echo "$head" > "$out/commit"
echo "$mode" > "$out/mode"
say "$root/$out"
case "$mode" in
  release) say "release done; scripts/release.sh --publish puts it out" ;;
  test) say "trial version done" ;;
  dry-run) say "dry run done" ;;
esac
