#!/bin/sh
# /usr/local/bin/enzimos-secrets: the Secret Service (oo7, as on the PC's enzimOS) for a user, unlocked
# without a prompt. Mail, Chats and the browser keep their passwords there.
#
# Each user's keyring (~/.local/share/keyrings/v1/login.keyring, oo7's format: secrets, labels and
# attribute values encrypted) is unlocked with a random password kept in Android's
# credential-encrypted storage (/data/misc_ce/0/enzimos-secrets/<user>, root only). Android opens that
# storage only once the PIN has been entered after a reboot (Gatekeeper checks it, with its own
# throttling), so a phone that is off or not yet unlocked gives away neither the password nor the
# secrets, and the PIN itself is never kept or seen here. A phone with no PIN opens it at boot, as
# Android does its own storage.
#
#   enzimos-secrets start [user bus]   root: oo7 as <user> (enzimos) on <bus> (the shell's), unlocked;
#                                    nothing if one runs there already. The shell calls it once
#                                    Android's user is unlocked (the shell's src/keyring.rs); fails, changing
#                                    nothing, while it is still locked.
#   enzimos-secrets keyfile <user>     root: the path of <user>'s password (made the first time)
#   enzimos-secrets serve [cmd…]       as the user, on its bus, the password on fd 3: oo7, then cmd
#                                    (the browser's launcher, whose private bus only exists there)
#
# gnome-keyring (an empty-password, plain-text keyring) is removed; oo7 moves its
# items over the first time (`*.keyring.migrated`), and the plain-text files are deleted then.
set -u
CE=/proc/1/root/data/misc_ce/0
DIR=$CE/enzimos-secrets
SHELL_BUS=unix:path=/tmp/enzimos-mobile-dbus.sock
DAEMON=/usr/lib/oo7-daemon
export PATH=/usr/local/bin:/usr/bin

say() { echo "enzimos-secrets: $*" >&2; }

# the name taken on the bus in $DBUS_SESSION_BUS_ADDRESS (waits up to $1 tenths of a second)
running() {
  i=0
  while :; do
    dbus-send --session --print-reply --dest=org.freedesktop.DBus /org/freedesktop/DBus \
      org.freedesktop.DBus.NameHasOwner string:org.freedesktop.secrets 2>/dev/null | grep -q 'boolean true' && return 0
    [ "$i" -ge "${1:-0}" ] && return 1
    i=$((i + 1)); sleep 0.1
  done
}

# the user's password file; made the first time, never replaced (a new password would leave the
# keyring locked for good). While Android's user is locked the folder can't be read or written
# (its names are encrypted; creating anything fails), and nothing changes.
keyfile() {
  u=$1; f=$DIR/$u
  [ -d $CE ] || { say "no Android storage at $CE"; return 1; }
  # (locked, the folder's name is encrypted: it isn't found, and making it fails)
  (umask 077; mkdir -p "$DIR") 2>/dev/null || { say "Android's storage is locked (enter the PIN first)"; return 1; }
  if [ ! -s "$f" ]; then
    # a keyring made with a password that is now gone: a new one would never open it
    h=$(getent passwd "$u" | cut -d: -f6)
    if [ -n "$h" ] && [ -e "$h/.local/share/keyrings/v1/login.keyring" ]; then
      say "$u's keyring password is gone ($f): its keyring stays locked; remove $h/.local/share/keyrings/v1 to start a new one"
      return 1
    fi
    t=$(umask 077; mktemp "$DIR/.new.XXXXXX" 2>/dev/null) || { say "Android's storage is locked"; return 1; }
    head -c 33 /dev/urandom | base64 > "$t" && [ -s "$t" ] && mv -n "$t" "$f"
    rm -f "$t"
    [ -s "$f" ] || { say "couldn't make $u's keyring password"; return 1; }
  fi
  echo "$f"
}

# plain-text keyrings oo7 has moved into its own (gnome-keyring's, the empty-password "Login")
tidy() {
  K=$1/.local/share/keyrings
  [ -e "$K/v1/login.keyring" ] || return 0
  for m in "$K"/*.keyring.migrated; do
    [ -e "$m" ] || continue
    rm -f "${m%.migrated}"
  done
  # gnome-keyring's pointer to its default keyring (oo7 keeps its own)
  [ -e "$K/login.keyring" ] || rm -f "$K/default"
}

case "${1:-}" in
  keyfile)
    [ "$(id -u)" = 0 ] || { say "root only"; exit 1; }
    keyfile "${2:?user}" ;;

  serve)
    shift
    [ "${1:-}" = -- ] && shift
    if { true <&3; } 2>/dev/null && [ -x $DAEMON ] && ! running 0; then
      # (its own session: it outlives nothing but its bus, which ends it)
      $DAEMON --login <&3 3<&- > "${XDG_RUNTIME_DIR:-/tmp}/oo7-daemon.log" 2>&1 &
      if running 50; then tidy "$HOME"; else say "oo7 didn't start (${XDG_RUNTIME_DIR:-/tmp}/oo7-daemon.log)"; fi
    fi
    exec 3<&-
    [ $# -gt 0 ] && exec "$@"
    exit 0 ;;

  start)
    [ "$(id -u)" = 0 ] || { say "root only"; exit 1; }
    U=${2:-enzimos}; BUS=${3:-$SHELL_BUS}
    id -u "$U" >/dev/null 2>&1 || { say "no user $U"; exit 1; }
    [ -x $DAEMON ] || { say "oo7 isn't installed"; exit 1; }
    export DBUS_SESSION_BUS_ADDRESS=$BUS
    running 0 && exit 0
    UID_=$(id -u "$U"); H=$(getent passwd "$U" | cut -d: -f6); R=/run/user/$UID_
    F=$(keyfile "$U") || exit 1
    # the shell's bus admits the apps' user (the same file enzimos-app-launch writes)
    C=/etc/dbus-1/session.d/enzimos.conf
    if [ "$BUS" = $SHELL_BUS ] && [ "$U" = enzimos ] && [ ! -f $C ]; then
      mkdir -p ${C%/*}
      cat > $C <<'CONF'
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<!-- enzim apps run as enzimos on the shell's session bus (enzimos-app-launch) -->
<busconfig>
  <policy context="default">
    <allow user="enzimos"/>
  </policy>
</busconfig>
CONF
      chmod 644 $C
      dbus-send --session --type=method_call --dest=org.freedesktop.DBus /org/freedesktop/DBus \
        org.freedesktop.DBus.ReloadConfig >/dev/null 2>&1
    fi
    mkdir -p "$R" && chown "$U:$U" "$R" && chmod 700 "$R"
    for d in .local .local/share .local/share/keyrings; do
      [ -d "$H/$d" ] || { mkdir -p "$H/$d" && chown "$U:$U" "$H/$d"; }
    done
    chmod 700 "$H/.local/share/keyrings"
    # the apps' passwords from before, in root's gnome-keyring (installs where the apps ran as root,
    # or as enzimos with root's keyring): oo7 moves them over from the user's folder
    if [ "$U" = enzimos ] && [ ! -e "$H/.local/share/keyrings/v1/login.keyring" ]; then
      for k in /root/.local/share/keyrings/*.keyring; do
        [ -f "$k" ] && [ ! -e "$H/.local/share/keyrings/${k##*/}" ] || continue
        cp "$k" "$H/.local/share/keyrings/" && chown "$U:$U" "$H/.local/share/keyrings/${k##*/}" \
          && chmod 600 "$H/.local/share/keyrings/${k##*/}"
      done
    fi
    setsid setpriv --reuid="$U" --regid="$U" --init-groups --no-new-privs --inh-caps=-all --bounding-set=-all \
      env -i HOME="$H" USER="$U" LOGNAME="$U" XDG_RUNTIME_DIR="$R" PATH=/usr/bin \
      DBUS_SESSION_BUS_ADDRESS="$BUS" "$0" serve 3<"$F" < /dev/null > /dev/null 2>&1 &
    running 60 || { say "oo7 didn't start for $U ($R/oo7-daemon.log)"; exit 1; }
    # moved over: root's plain-text copies go too
    if [ "$U" = enzimos ] && [ -e "$H/.local/share/keyrings/v1/login.keyring" ]; then
      for k in /root/.local/share/keyrings/*.keyring; do
        [ -f "$k" ] && [ -e "$H/.local/share/keyrings/${k##*/}.migrated" ] && rm -f "$k"
      done
      [ -e /root/.local/share/keyrings/login.keyring ] || rm -f /root/.local/share/keyrings/default
    fi
    exit 0 ;;

  *)
    sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'
    exit 2 ;;
esac
