#!/bin/sh
# Builds cozydev in release and assembles build/cozydev.app: the binary, the hooks' helper, the
# Info.plist, the scene's shader bundle, Lighthouse's baked scene file, the terminfo entry and Ghostty's shell integration and themes
# from build/ghostty/share, and the studio (cozydev-theme beside the app, ThemeKit's
# resources, the theme skill with the files it reads, the bundled themes' sources, make-theme.sh, share-theme.sh and
# their stamp), and Sparkle.framework without its XPC services, signed inside out under the hardened runtime (ad hoc
# unless COZYDEV_SIGN_IDENTITY names an identity). Run scripts/ghostty.sh first when
# build/ghostty is missing or stale.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd -P)
cd "$root"
# Which commit this package will be, taken before anything is built: the commit on a clean tree, else "dirty". It is
# written only when the bundle gets to its end with the tree unchanged, and the last run's word goes first.
rm -f build/bundle.commit
commit_at_start=dirty
[ -z "$(git status --porcelain)" ] && commit_at_start=$(git rev-parse HEAD)

# The version and the channel: App/release.conf holds the version, and COZYDEV_CHANNEL (unset, release or test) says
# which feed the package follows. Unset, it follows none and carries no updater key at all. test needs
# COZYDEV_TEST_FEED_URL, the address of a feed served from this machine, and may take COZYDEV_BUILD, a trial
# version's own build number in place of the file's. Checked before anything is built.
. App/release.conf
channel=${COZYDEV_CHANNEL:-}
if [ -n "${COZYDEV_BUILD:-}" ]; then
  [ "$channel" = test ] || { echo "bundle: COZYDEV_BUILD is for the test channel alone; a release takes BUILD from App/release.conf" >&2; exit 1; }
  printf '%s' "$COZYDEV_BUILD" | grep -Eq '^[1-9][0-9]*$' || { echo "bundle: COZYDEV_BUILD '$COZYDEV_BUILD' is not a whole number above 0" >&2; exit 1; }
  BUILD=$COZYDEV_BUILD
fi
case "$channel" in
  "") ;;
  release)
    [ -n "$PUBLIC_KEY" ] || { echo "bundle: PUBLIC_KEY is empty in App/release.conf; the release channel needs it" >&2; exit 1; }
    [ -n "$FEED_URL" ] || { echo "bundle: FEED_URL is empty in App/release.conf; the release channel needs it" >&2; exit 1; } ;;
  test)
    [ -n "$TEST_PUBLIC_KEY" ] || { echo "bundle: TEST_PUBLIC_KEY is empty in App/release.conf; the test channel needs it" >&2; exit 1; }
    [ -n "${COZYDEV_TEST_FEED_URL:-}" ] || { echo "bundle: COZYDEV_TEST_FEED_URL is not set; the test channel needs a feed address (see App/release.conf)" >&2; exit 1; } ;;
  *) echo "bundle: COZYDEV_CHANNEL is '$channel', not release or test" >&2; exit 1 ;;
esac

# A kit built from other patches would ship beside a config made for these,
# silently: refuse it before anything is built.
scripts/ghostty.sh --stale || { echo "bundle: run scripts/ghostty.sh first" >&2; exit 1; }

share=build/ghostty/share
for needed in "$share/terminfo" "$share/ghostty/shell-integration" "$share/ghostty/themes"; do
  [ -d "$needed" ] || { echo "bundle: $needed is missing; run scripts/ghostty.sh" >&2; exit 1; }
done

# The SDK stamp: scripts/sdk-flags.sh sets sdk_flags, several words on purpose (scripts/theme gives them too).
. scripts/sdk-flags.sh
# shellcheck disable=SC2086
swift build -c release $sdk_flags --product cozydev
# shellcheck disable=SC2086
swift build -c release $sdk_flags --product cozydev-hook
# shellcheck disable=SC2086
swift build -c release $sdk_flags --product cozydev-theme
# shellcheck disable=SC2086
bin=$(swift build -c release $sdk_flags --show-bin-path)

app=build/cozydev.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers" "$app/Contents/Resources/ghostty"
cp "$bin/cozydev" "$app/Contents/MacOS/cozydev"
# The helper Claude Code's hooks run; the app copies it to
# ~/.local/state/cozydev/bin when hooks are installed.
cp "$bin/cozydev-hook" "$app/Contents/Helpers/cozydev-hook"
cp App/Info.plist "$app/Contents/Info.plist"
# The version, always; the feed and its key only for a channel, with every demand Sparkle's own prompt would otherwise
# ask the person about (SUEnableAutomaticChecks) or that keeps a feed or an archive from being believed unsigned.
plist="$app/Contents/Info.plist"
pb() { /usr/libexec/PlistBuddy -c "$1" "$plist"; }
pb "Set :CFBundleShortVersionString $VERSION"
pb "Set :CFBundleVersion $BUILD"
if [ -n "$channel" ]; then
  if [ "$channel" = release ]; then feed=$FEED_URL; key=$PUBLIC_KEY; else feed=$COZYDEV_TEST_FEED_URL; key=$TEST_PUBLIC_KEY; fi
  pb "Add :SUFeedURL string $feed"
  pb "Add :SUPublicEDKey string $key"
  pb "Add :SUVerifyUpdateBeforeExtraction bool true"
  pb "Add :SURequireSignedFeed bool true"
  pb "Add :SUEnableAutomaticChecks bool true"
  # Never the box that would install without asking.
  pb "Add :SUAllowsAutomaticUpdates bool false"
  if [ "$channel" = test ]; then
    pb "Add :NSAppTransportSecurity dict"
    pb "Add :NSAppTransportSecurity:NSAllowsLocalNetworking bool true"
  fi
fi
# The updater, as Sparkle ships it (its links kept, never -L) but for the XPC services, which only a sandboxed app
# needs; cozydev finds it through its search path @executable_path/../Frameworks. Its binaries are never stripped.
mkdir -p "$app/Contents/Frameworks"
cp -R "$bin/Sparkle.framework" "$app/Contents/Frameworks/"
rm -rf "$app/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices"
rm -f "$app/Contents/Frameworks/Sparkle.framework/XPCServices"
# The scene's compiled shaders (default.metallib), which SceneRenderer
# looks for in Contents/Resources.
cp -R "$bin/cozydev_SceneEngine.bundle" "$app/Contents/Resources/"
# The man's and the klump's baked sheets (cozydev-theme man), which
# ManSprites looks for in Contents/Resources.
cp -R "$bin/cozydev_CozyCore.bundle" "$app/Contents/Resources/"
# The themes the menu offers: every one on Themes/bundled.json, a shared
# theme's (a row with "community": true) too, as baked and committed
# (cozydev-theme bake Themes/<id>). The app reads them from
# Contents/Resources/themes and never runs a theme's JavaScript.
mkdir -p "$app/Contents/Resources/themes"
cp Themes/bundled.json "$app/Contents/Resources/themes/bundled.json"
ids=$(python3 -I -c 'import json,sys; print("\n".join(str(r.get("id")) for r in json.load(open("Themes/bundled.json"))["themes"]))')
# The rows without "community": the five, whose sources the studio carries.
studio_ids=$(python3 -I -c 'import json,sys; print("\n".join(str(r.get("id")) for r in json.load(open("Themes/bundled.json"))["themes"] if r.get("community") is not True))')
while IFS= read -r id; do
  # The id is checked before any path is built from it.
  if ! printf '%s' "$id" | grep -Eq '^[a-z0-9-]{1,40}$'; then
    echo "bundle: theme id '$id' on Themes/bundled.json is not 1-40 of a-z, 0-9 and -" >&2
    exit 1
  fi
  if [ ! -f "Themes/$id/$id.scene.json" ]; then
    echo "bundle: theme '$id' is on Themes/bundled.json but Themes/$id/$id.scene.json is missing" >&2
    exit 1
  fi
  cp "Themes/$id/$id.scene.json" "$app/Contents/Resources/themes/$id.scene.json"
done <<EOF
$ids
EOF
cp -R "$share/terminfo" "$app/Contents/Resources/terminfo"
cp -R "$share/ghostty/shell-integration" "$share/ghostty/themes" "$app/Contents/Resources/ghostty/"

# --- The icon, compiled from the drawings in App/Icon at every bundle: AppIcon (Assets.car and AppIcon.icns) and the
# badge of the theme file's icon (ThemeBadge, named by the plist's UTTypeIcons). actool's partial plist must name the
# icon, or the package would carry a catalog nothing points at.
command -v xcrun >/dev/null && xcrun --find actool >/dev/null 2>&1 || { echo "bundle: actool is missing; install Xcode" >&2; exit 1; }
rm -rf build/icon
python3 -I scripts/icon.py App/Icon build/icon/Assets.xcassets
xcrun actool build/icon/Assets.xcassets --compile "$app/Contents/Resources" --app-icon AppIcon \
  --platform macosx --minimum-deployment-target 15.0 --standalone-icon-behavior all \
  --output-partial-info-plist build/icon/partial.plist >build/icon/actool.log 2>&1 \
  || { cat build/icon/actool.log >&2; echo "bundle: actool failed" >&2; exit 1; }
for key in CFBundleIconFile CFBundleIconName; do
  grep -q "<key>$key</key>" build/icon/partial.plist \
    || { echo "bundle: actool's partial plist does not name $key" >&2; exit 1; }
done

# --- The licence and the third-party notices, which the licences of what the package holds require to travel with it.
cp LICENSE THIRD_PARTY_NOTICES.md "$app/Contents/Resources/"

# --- The studio: what a person needs to make a theme without the repository.
# The tool lies beside the app, so every tab has it on its PATH (Ghostty puts
# Contents/MacOS there), with ThemeKit's resources (cozy.js, page.js), which
# the tool looks for in Contents/Resources.
studio="$app/Contents/Resources/studio"
mkdir -p "$studio/Themes"
cp "$bin/cozydev-theme" "$app/Contents/MacOS/cozydev-theme"
cp -R "$bin/cozydev_ThemeKit.bundle" "$app/Contents/Resources/"

# --- The skill, without in-the-repo.md, which is the repository's alone, and
# without dot files.
cp -R .claude/skills/cozydev-theme "$studio/skill"
rm -f "$studio/skill/in-the-repo.md"
find "$studio/skill" -name '.*' -prune -exec rm -rf {} +

# --- The files the skill points at outside itself (reading.list, one repository
# path a line), copied fresh at every bundle to skill/reading/<last component>,
# where the skill names them reading/<name>. A missing file, or two lines with
# one last component, fail the bundle rather than ship a pointer to nothing.
mkdir -p "$studio/skill/reading"
while IFS= read -r path; do
  [ -n "$path" ] || continue
  # A line is a path inside the repository: never absolute, never through `..`.
  case "/$path/" in
    //*|*/../*)
      echo "bundle: reading.list line '$path' is not a path inside the repository" >&2
      exit 1 ;;
  esac
  name=$(basename "$path")
  if [ ! -f "$path" ]; then
    echo "bundle: reading.list names $path, which is not in the repository" >&2
    exit 1
  fi
  if [ -e "$studio/skill/reading/$name" ]; then
    echo "bundle: reading.list has two files named $name; the skill could not tell them apart" >&2
    exit 1
  fi
  cp "$path" "$studio/skill/reading/$name"
done < .claude/skills/cozydev-theme/reading.list

# --- The bundled themes' sources: each id's manifest, moments and scripts,
# never its reference frames or its baked scene file. Only the five's: a
# shared theme ships its scene file alone, so the work folder never gets a
# Themes/<id>/ for one. Each id was checked above, as a row of the list, before
# any path was built from it.
while IFS= read -r id; do
  mkdir -p "$studio/Themes/$id"
  cp "Themes/$id/manifest.json" "Themes/$id/moments.json" "Themes/$id/"*.js "$studio/Themes/$id/"
done <<EOF
$studio_ids
EOF

# --- What the Make Your Own Theme tab's first line runs.
cp App/studio/make-theme.sh "$studio/make-theme.sh"
chmod 755 "$studio/make-theme.sh"
cp App/studio/share-theme.sh "$studio/share-theme.sh"
chmod 755 "$studio/share-theme.sh"

# --- The binaries without their debug map: it names every object file by
# the absolute path it was built at, the build machine's home folder among
# them. Their global symbols stay, which smoke's look for a JavaScript
# engine in the app reads.
for binary in MacOS/cozydev MacOS/cozydev-theme Helpers/cozydev-hook; do
  strip -S "$app/Contents/$binary"
  # And without a search path into the build machine's toolchain: only these two may stay.
  otool -l "$app/Contents/$binary" | sed -n 's/^ *path \(.*\) (offset [0-9]*)$/\1/p' | while IFS= read -r rpath; do
    case "$rpath" in
      /usr/lib/swift|@executable_path/../Frameworks) ;;
      *) install_name_tool -delete_rpath "$rpath" "$app/Contents/$binary" ;;
    esac
  done
done

# --- The stamp, written last before signing: the SHA-256 of the list
# `shasum -a 256` gives for the tool, every file of ThemeKit's resources
# (cozy.js, page.js: a change to cozy.js alone changes bakes and leaves the
# tool's bytes alone) and every file under studio/ but the stamp, named by
# their paths inside Contents and in LC_ALL=C order. A change to any of them
# changes it. Signing then changes the tool's own bytes, so the
# stamp is of the tool as stripped above, before signing.
stamp=$(
  cd "$app/Contents" && {
    echo MacOS/cozydev-theme
    find Resources/cozydev_ThemeKit.bundle -type f
    find Resources/studio -type f ! -path Resources/studio/stamp
  } | LC_ALL=C sort | while IFS= read -r file; do shasum -a 256 "$file"; done | shasum -a 256 | cut -c1-64
)
printf '%s\n' "$stamp" > "$studio/stamp"

# --- Signed inside out under the hardened runtime: Sparkle's parts and each helper with their own ids and no
# entitlements, then the app with the file's. COZYDEV_SIGN_IDENTITY is a Developer ID; the default, -, signs ad hoc,
# and an ad hoc app carries App/cozydev-dev.entitlements, the one exception that lets it load Sparkle: ad hoc
# signatures name no team, and library validation refuses a framework whose team is not the app's. Never --deep to
# sign.
identity=${COZYDEV_SIGN_IDENTITY:--}
timestamp=
entitlements=App/cozydev.entitlements
if [ "$identity" = "-" ]; then entitlements=App/cozydev-dev.entitlements; else timestamp=1; fi
sign() { codesign -f -s "$identity" -o runtime ${timestamp:+--timestamp} "$@"; }
fw="$app/Contents/Frameworks/Sparkle.framework"
sign "$fw/Versions/B/Autoupdate"
sign "$fw/Versions/B/Updater.app"
sign "$fw"
sign -i io.cozydev.cozydev.cozydev-hook  "$app/Contents/Helpers/cozydev-hook"
sign -i io.cozydev.cozydev.cozydev-theme "$app/Contents/MacOS/cozydev-theme"
sign --entitlements "$entitlements" "$app"
codesign --verify --deep --strict "$app"
echo "bundle: $root/$app"
echo "bundle: $(du -sh "$app" | cut -f1) in all; the tool $(du -sh "$app/Contents/MacOS/cozydev-theme" | cut -f1), the studio $(du -sh "$studio" | cut -f1)"
# The last word: the stamp and the search paths of what was made, whatever the build did.
scripts/bundle-check "$app"
# For smoke's word to release.sh: the commit this package was built from, if the tree stayed as it was.
if [ "$commit_at_start" != dirty ] && [ -z "$(git status --porcelain)" ] && [ "$(git rev-parse HEAD)" = "$commit_at_start" ]; then
  echo "$commit_at_start" > build/bundle.commit
else
  echo dirty > build/bundle.commit
fi
