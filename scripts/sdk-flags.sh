# Sourced by scripts/bundle.sh and scripts/theme: sets sdk_flags, which every `swift build -c release` is given.
# Without them SwiftPM links with the SDK stamped as the deployment target's version; with them the binary says the
# SDK it was built with. The two scripts build into the same folder, so differing flags would rebuild everything at
# each turn between them.
sdk_path=$(xcrun --sdk macosx --show-sdk-path)
# The flags are expanded unquoted by their users, so a path with a space would split into several words.
case "$sdk_path" in
  *[[:space:]]*) echo "sdk-flags: the SDK path has a space in it ($sdk_path); install Xcode where it has none" >&2; exit 1 ;;
esac
sdk_flags="-Xswiftc -Xclang-linker -Xswiftc -isysroot -Xswiftc -Xclang-linker -Xswiftc $sdk_path"
