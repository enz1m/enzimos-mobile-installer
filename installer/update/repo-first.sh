#!/bin/sh
# repo-first.sh [pacman.conf]: enzimOS Mobile's repository section first of the repositories in
# pacman.conf (added when it's missing, moved when it's elsewhere). pacman takes a replacement
# (Arch's bubblewrap by enzimos-mobile-flatpak) only from a repository listed before the one the
# replaced package comes from. Run by installer/install.sh `repo` and by enzimos-update.
set -eu
C=${1:-/etc/pacman.conf}
REPO=enzimos-mobile
# shellcheck disable=SC2016  # (pacman's own variables)
SERVER='https://mobile-packages.enzim.dev/$repo/$arch'
first=$(grep -E '^\[[^]]+\]' "$C" | grep -vx '\[options\]' | head -1)
[ "$first" = "[$REPO]" ] && exit 0
tmp=$(mktemp "$C.XXXXXX")
awk -v sect="[$REPO]" -v server="$SERVER" '
  # the section and its comment line out, wherever they are
  $0 == sect { skip = 1; next }
  /^\[/ { skip = 0 }
  skip { next }
  /^# enzimOS Mobile: / { next }
  # and in again, before the first repository
  !done && /^\[/ && $0 != "[options]" {
    print "# enzimOS Mobile: the shell, apps, system and drivers (Settings → System update)"
    print sect; print "SigLevel = Required DatabaseRequired"; print "Server = " server; print ""
    done = 1
  }
  { print }' "$C" > "$tmp"
chmod 644 "$tmp" && mv -f "$tmp" "$C"
