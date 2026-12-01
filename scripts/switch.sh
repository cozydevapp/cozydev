#!/bin/sh
# The switch to a clean public repository, with the private notes in a repository of their own beside it.
#
# Today's repository and folder become the archive (Fiddy134/cozydev-archive, ~/cozydev-archive), whole and private.
# A new repository of one commit takes the name Fiddy134/cozydev and the folder ~/cozydev; it holds main's tree but
# the private paths (scripts/private-paths). Those go into Fiddy134/cozydev-private, cloned at ~/cozydev/private and
# reached through ignored symlinks on their old paths, so the work reads them where it always did.
#
# Run it from outside ~/cozydev, from a copy, since the folder moves:
#   cd ~ && cp ~/cozydev/scripts/switch.sh /tmp/ && sh /tmp/switch.sh
#
#   --dry-run [--ref <branch>]      stage and check in a temp folder, print the rest; nothing else changes
#   --rehearse <dir> [--ref <branch>] [--fail-at 3b|7]
#                                   the whole switch on a copy in <dir>, GitHub replaced by bare repositories there
#   --from <step>                   resume the real run at a step (1 2 3a 3b 4 5 6 7 8)
#   (none)                          the real switch
#
# Every step says `done: <step>`. Up to 3b nothing outside the stage and the new private repository has changed; 5
# is the point of no return. On a failure the steps done are listed with the command that resumes.
set -eu

LOGIN=Fiddy134
IDENTITY_NAME=Fiddy134
IDENTITY_EMAIL=198393870+Fiddy134@users.noreply.github.com
STEPS="1 2 3a 3b 4 5 6 7 8"

mode=real
ref=main
from=1
fail_at=
rehearse_dir=
while [ $# -gt 0 ]; do
  case $1 in
    --dry-run) mode=dry ;;
    --rehearse) mode=rehearse; rehearse_dir=${2:?--rehearse needs a folder}; shift ;;
    --ref) ref=${2:?--ref needs a branch}; shift ;;
    --from) from=${2:?--from needs a step}; shift ;;
    --fail-at) fail_at=${2:?--fail-at needs a step}; shift ;;
    *) sed -n '2,19p' "$0" >&2; exit 2 ;;
  esac
  shift
done

case " $STEPS " in
  *" $from "*) ;;
  *) echo "switch: --from takes one of: $STEPS" >&2; exit 2 ;;
esac

if [ "$mode" = rehearse ]; then
  mkdir -p "$rehearse_dir"
  rehearse_dir=$(cd "$rehearse_dir" && pwd -P)
  home=$rehearse_dir/home
  remotes=$rehearse_dir/remotes
  real_src=$HOME/cozydev
else
  home=$HOME
fi
src=$home/cozydev
archive=$home/cozydev-archive
state=$home/.cozydev-switch-state

case "$(pwd -P)/" in
  "$HOME/cozydev/"*) echo "switch: run it from outside ~/cozydev (cd ~ first)" >&2; exit 2 ;;
esac

done_steps=
current=
say_done() { done_steps="$done_steps $1"; echo "done: $1 $2"; }
on_exit() {
  status=$?
  if [ $status -ne 0 ] && [ -n "$current" ]; then
    echo >&2
    echo "switch: step $current failed. Done:${done_steps:- none}." >&2
    case $mode in
      real) echo "switch: after fixing the cause, resume with: sh $0 --from $current" >&2 ;;
      rehearse) echo "switch: resume with: sh $0 --rehearse $rehearse_dir --ref $ref --from $current" >&2 ;;
    esac
  fi
}
trap on_exit EXIT

runs() {  # whether step $1 runs: it is at or after --from
  for s in $STEPS; do
    [ "$s" = "$from" ] && return 0
    [ "$s" = "$1" ] && return 1
  done
  return 1
}

identity() {  # sets the identity in the repository at $1
  git -C "$1" config user.name "$IDENTITY_NAME"
  git -C "$1" config user.email "$IDENTITY_EMAIL"
}

repo_exists() {  # "owner/name": exactly this name exists; any other error of gh stops the switch with gh's words
  if shown=$(gh repo view "$1" --json nameWithOwner -q .nameWithOwner 2>&1); then
    [ "$shown" = "$1" ]
  else
    case $shown in
      *"Could not resolve to a Repository"*|*"not found"*) return 1 ;;
      *) echo "switch: gh repo view $1 failed: $shown" >&2; exit 1 ;;
    esac
  fi
}

# A GitHub repository, or in a rehearsal a bare one, made if missing and pushed to; again on a resume.
publish() {  # name folder
  name=$1
  dir=$2
  if [ "$mode" = rehearse ]; then
    bare=$remotes/$name.git
    if [ ! -d "$bare" ]; then
      git init -q --bare "$bare"
      if [ "$fail_at" = "$current" ]; then
        printf '#!/bin/sh\necho refused by the rehearsal >&2\nexit 1\n' > "$bare/hooks/pre-receive"
        chmod +x "$bare/hooks/pre-receive"
      fi
    fi
    git -C "$dir" remote get-url origin >/dev/null 2>&1 || git -C "$dir" remote add origin "$bare"
    git -C "$dir" push -q -u origin main
  else
    # Exactly this name: after the rename GitHub redirects the old name to the archive, and a view of it there
    # would pass for the new repository.
    if ! repo_exists "$LOGIN/$name"; then
      gh repo create "$LOGIN/$name" --private --source "$dir" --push
    else
      git -C "$dir" remote get-url origin >/dev/null 2>&1 \
        || git -C "$dir" remote add origin "https://github.com/$LOGIN/$name.git"
      git -C "$dir" push -u origin main
    fi
  fi
}

# --- A rehearsal's copy: today's repository as a bare remote and a clone of it with worktrees and stand-ins.
if [ "$mode" = rehearse ] && [ "$from" = 1 ]; then
  [ ! -e "$home" ] || { echo "switch: $home exists; give an empty folder" >&2; exit 2; }
  mkdir -p "$home" "$remotes"
  git clone -q --bare --no-hardlinks "$real_src" "$remotes/cozydev.git"
  git clone -q "$remotes/cozydev.git" "$src"
  git -C "$src" checkout -q -B main "origin/$ref"
  git -C "$src" push -q -f origin main
  git -C "$src" worktree add -q "$src/.claude/worktrees/one" -b one
  git -C "$src" worktree add -q --detach "$src/.claude/worktrees/two"
  mkdir -p "$src/build/ghostty" "$src/.claude" "$src/.superpowers/sdd/x" "$src/cozydev inspo" "$src/.obsidian" \
    "$src/docs/research/rehearsal/__pycache__"
  echo '{}' > "$src/.claude/settings.local.json"
  echo ledger > "$src/.superpowers/sdd/x/progress.md"
  echo picture > "$src/cozydev inspo/a note.txt"
  echo ignored > "$src/docs/research/rehearsal/__pycache__/x.pyc"
  echo '{}' > "$src/Themes/lighthouse/lighthouse.scene.map.json"
  ref=main
fi

stage_of() { [ -f "$state" ] && sed -n 's/^STAGE=//p' "$state" || true; }

# --- 1. Preconditions.
if runs 1; then
  current=1
  [ "$mode" = dry ] || [ ! -e "$archive" ] || { echo "switch: $archive exists" >&2; exit 1; }
  if [ "$mode" = real ]; then
    git -C "$src" fetch -q origin
    [ "$(git -C "$src" rev-parse --abbrev-ref HEAD)" = main ] || { echo "switch: ~/cozydev is not on main" >&2; exit 1; }
    [ "$(git -C "$src" rev-parse main)" = "$(git -C "$src" rev-parse origin/main)" ] \
      || { echo "switch: main is not origin/main; merge and push first" >&2; exit 1; }
    [ "$(gh api user -q .login)" = "$LOGIN" ] || { echo "switch: gh is not logged in as $LOGIN (gh auth switch)" >&2; exit 1; }
    for name in cozydev-private cozydev-archive; do
      ! repo_exists "$LOGIN/$name" || { echo "switch: $LOGIN/$name exists already" >&2; exit 1; }
    done
    if pgrep -f "$HOME/cozydev/" >/dev/null || lsof +d "$src" >/dev/null 2>&1; then
      echo "switch: something runs from ~/cozydev (a Claude session, the theme server, the app); close it first:" >&2
      pgrep -fl "$HOME/cozydev/" >&2 || true
      exit 1
    fi
  fi
  if [ "$mode" != dry ]; then
    dirty=$(git -C "$src" status --porcelain | grep -v '^?? "cozydev inspo/"$' || true)
    [ -z "$dirty" ] || { echo "switch: ~/cozydev has changes:" >&2; echo "$dirty" >&2; exit 1; }
  fi
  say_done 1 preconditions
fi

# --- 2. Stage: main's tree, the private paths moved beside it, both .gitignores, the guard over the public part.
if runs 2; then
  current=2
  stage=$(mktemp -d "${TMPDIR:-/tmp}/cozydev-switch.XXXXXX")
  [ "$mode" = dry ] || printf 'STAGE=%s\n' "$stage" > "$state"
  mkdir -p "$stage/public" "$stage/private"
  git -C "$src" archive "$ref" | tar -x -C "$stage/public"
  while IFS= read -r path; do
    case $path in ''|'#'*) continue ;; esac
    [ -e "$stage/public/$path" ] || { echo "switch: $path is not in $ref" >&2; exit 1; }
    mkdir -p "$stage/private/$(dirname "$path")"
    mv "$stage/public/$path" "$stage/private/$path"
  done < "$stage/public/scripts/private-paths"
  git -C "$src" ls-files -z --others --ignored --exclude-standard -- docs | (cd "$src" && xargs -0 -I{} sh -c \
    'mkdir -p "$1/$(dirname "$2")" && cp -p "$2" "$1/$2"' _ "$stage/private" {})
  cp "$stage/public/.gitignore" "$stage/private/.gitignore"
  {
    echo
    echo "# The private notes: their own repository (cozydev-private), cloned at private/ and reached through these links."
    echo "/private/"
    sed -e '/^$/d' -e '/^#/d' -e 's#^#/#' "$stage/public/scripts/private-paths"
    echo "/.claude/settings.local.json"
    echo "/cozydev inspo/"
  } >> "$stage/public/.gitignore"
  words=$stage/private/docs/public-check.words
  [ -f "$words" ] || { echo "switch: no word list at $words" >&2; exit 1; }
  grep -qv -e '^[[:space:]]*$' -e '^[[:space:]]*#' "$words" \
    || { echo "switch: the word list at $words has no words, so nothing would be checked" >&2; exit 1; }
  "$stage/public/scripts/public-check" tree "$stage/public" --words "$words"
  echo "switch: the public tree's pointers into docs/ (each should be allowed):"
  grep -rn --exclude-dir=.git "docs/" "$stage/public/Sources" "$stage/public/Tests" "$stage/public/scripts" \
    "$stage/public/App" "$stage/public/Themes" "$stage/public/spike" "$stage/public/THIRD_PARTY_NOTICES.md" \
    "$stage/public/.claude" 2>/dev/null | sed "s#$stage/public/#  #" | cut -c1-160 || true
  say_done 2 "stage at $stage"
fi
stage=${stage:-$(stage_of)}
[ -n "$stage" ] && [ -d "$stage" ] || { echo "switch: no stage; resume from 2" >&2; exit 1; }

# --- 3a. One commit in each, checked as git will push it.
if runs 3a; then
  current=3a
  for side in public private; do
    dir=$stage/$side
    [ -d "$dir/.git" ] || git -C "$dir" init -q -b main
    identity "$dir"
    git -C "$dir" add -A
  done
  git -C "$stage/public" rev-parse -q --verify HEAD >/dev/null \
    || git -C "$stage/public" commit -q -m "cozydev as it stands before its first release"
  git -C "$stage/private" rev-parse -q --verify HEAD >/dev/null \
    || git -C "$stage/private" commit -q -m "The private notes of cozydev: designs, plans, write-ups, the handoff and the process skills"
  words=$stage/private/docs/public-check.words
  (cd "$stage/public" && scripts/public-check head --words "$words")
  sha=$(git -C "$stage/public" rev-parse HEAD)
  (cd "$stage/public" && printf 'refs/heads/main %s refs/heads/main %s\n' "$sha" 0000000000000000000000000000000000000000 \
    | scripts/public-check push none none --words "$words")
  [ "$(git -C "$stage/public" rev-list --count HEAD)" = 1 ] || { echo "switch: the public repository has more than one commit" >&2; exit 1; }
  say_done 3a "one commit each, the public one clean"
fi

if [ "$mode" = dry ]; then
  current=
  cat <<EOF

The rest, not run in a dry run:
  3b  gh repo create $LOGIN/cozydev-private --private --source "$stage/private" --push
  4   git -C ~/cozydev push origin --all && git -C ~/cozydev push origin --tags
      git -C ~/cozydev remote set-url origin https://github.com/$LOGIN/cozydev-archive.git
      git -C ~/cozydev remote set-url --push origin no-push://archive
  5   gh repo rename cozydev-archive -R $LOGIN/cozydev --yes        (the point of no return)
      mv ~/cozydev ~/cozydev-archive
      git -C ~/cozydev-archive worktree repair ~/cozydev-archive/.claude/worktrees/*
  6   mv "$stage/public" ~/cozydev && mv "$stage/private" ~/cozydev/private, the links,
      and from the archive: build/ .build/ .claude/settings.local.json .superpowers/ .obsidian/ "cozydev inspo/"
      Themes/*/*.scene.map.json
  7   scripts/public-check --install && gh repo create $LOGIN/cozydev --private --source ~/cozydev --push
EOF
  exit 0
fi

# --- 3b. The private repository on GitHub.
if runs 3b; then
  current=3b
  publish cozydev-private "$stage/private"
  say_done 3b "cozydev-private holds the notes"
fi

# --- 4. The archive made whole on its remote, and its push closed before the name is given away.
if runs 4; then
  current=4
  if [ "$mode" = real ]; then
    archive_url=https://github.com/$LOGIN/cozydev-archive.git
  else
    archive_url=$remotes/cozydev-archive.git
  fi
  if [ "$(git -C "$src" remote get-url --push origin)" != no-push://archive ]; then
    git -C "$src" push -q origin --all
    git -C "$src" push -q origin --tags
  fi
  git -C "$src" remote set-url origin "$archive_url"
  git -C "$src" remote set-url --push origin no-push://archive
  [ "$(git -C "$src" remote get-url --push origin)" = no-push://archive ] || { echo "switch: the push URL did not take" >&2; exit 1; }
  say_done 4 "the archive's push is closed"
fi

# --- 5. The point of no return: the name, then the folder.
if runs 5; then
  current=5
  if [ "$mode" = real ]; then
    repo_exists "$LOGIN/cozydev-archive" || gh repo rename cozydev-archive -R "$LOGIN/cozydev" --yes
  else
    [ -d "$remotes/cozydev-archive.git" ] || mv "$remotes/cozydev.git" "$remotes/cozydev-archive.git"
  fi
  [ -e "$archive" ] || mv "$src" "$archive"
  set --
  for tree in "$archive"/.claude/worktrees/*; do [ -d "$tree" ] && set -- "$@" "$tree"; done
  [ $# -eq 0 ] || git -C "$archive" worktree repair "$@"
  for tree in "$@"; do
    git -C "$tree" status --porcelain >/dev/null || { echo "switch: the worktree $tree did not come back" >&2; exit 1; }
  done
  say_done 5 "the archive is $archive"
fi

# --- 6. The new folder: the public tree, the private one inside it, the links, and what was only local.
if runs 6; then
  current=6
  if [ ! -e "$src" ]; then
    mv "$stage/public" "$src"
  fi
  [ -e "$src/private" ] || mv "$stage/private" "$src/private"
  while IFS= read -r path; do
    case $path in ''|'#'*) continue ;; esac
    up=$(echo "$path" | sed -e 's#[^/]*/#../#g' -e 's#[^/]*$##')
    [ -L "$src/$path" ] || ln -s "${up}private/$path" "$src/$path"
  done < "$src/scripts/private-paths"
  for local in build .build .claude/settings.local.json .superpowers .obsidian "cozydev inspo"; do
    if [ -e "$archive/$local" ] && [ ! -e "$src/$local" ]; then
      mkdir -p "$(dirname "$src/$local")"
      mv "$archive/$local" "$src/$local"
    fi
  done
  for map in "$archive"/Themes/*/*.scene.map.json; do
    [ -f "$map" ] || continue
    rel=${map#"$archive"/}
    [ -e "$src/$rel" ] || mv "$map" "$src/$rel"
  done
  [ -z "$(git -C "$src" status --porcelain)" ] || { echo "switch: the new folder is not clean:" >&2; git -C "$src" status --short >&2; exit 1; }
  say_done 6 "the new folder is $src"
fi

# --- 7. The new repository on GitHub, pushed through its own guard.
if runs 7; then
  current=7
  (cd "$src" && scripts/public-check --install >/dev/null)
  publish cozydev "$src"
  say_done 7 "the new cozydev holds one commit"
fi

current=
rm -f "$state"
[ -z "$stage" ] || rmdir "$stage" 2>/dev/null || true
echo
echo "The switch is done. Open a new Claude Code session in ~/cozydev and say: \"Läs docs/HANDOFF.md; kontrollen efter bytet\"."
