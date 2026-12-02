#!/usr/bin/env bash
# Set up or update the enzimOS mobile workspace: every repo the phone build needs, side by side, at
# the commits workspace.tsv pins. This repo sits at <workspace>/os/enzimos-mobile-installer.
#
#   tools/workspace.sh [--latest] [--with-desktop]
#
#   --latest        check out each repo's branch tip instead of the pinned commit
#   --with-desktop  also fetch the desktop shell's submodules (desktop mode; several GB)
#
# A repo that is missing is cloned; one that is there is fetched and checked out, unless it has
# local changes (then it is left alone and reported).
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
WS=${ENZ_WORKSPACE:-$(cd "$HERE/../.." && pwd)}
LATEST=0; DESKTOP=0
for a in "$@"; do
  case $a in
    --latest) LATEST=1;; --with-desktop) DESKTOP=1;;
    -h|--help) sed -n '2,12p' "$0"; exit 0;;
    *) echo "unknown option: $a" >&2; exit 2;;
  esac
done
echo "workspace: $WS"
while IFS=$'\t' read -r path url branch commit; do
  case $path in ''|'#'*) continue;; esac
  dir=$WS/$path
  if [ ! -d "$dir/.git" ]; then
    mkdir -p "$(dirname "$dir")"
    git clone -q --branch "$branch" "$url" "$dir"
  elif [ -n "$(git -C "$dir" status --porcelain --untracked-files=no)" ]; then
    echo "  $path: local changes, left alone"; continue
  else
    git -C "$dir" fetch -q origin "$branch"
  fi
  if [ $LATEST = 1 ]; then
    git -C "$dir" checkout -q -B "$branch" "origin/$branch"
  else
    git -C "$dir" checkout -q -B "$branch" "$commit"
  fi
  if [ $DESKTOP = 1 ] && [ -f "$dir/.gitmodules" ]; then git -C "$dir" submodule update -q --init --recursive; fi
  echo "  $path: $(git -C "$dir" rev-parse --short HEAD) ($branch)"
done < "$HERE/workspace.tsv"
