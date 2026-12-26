#!/bin/sh
# /usr/local/bin/enzimos-app-launch <program> [args…]: the Exec of the enzim apps' .desktop entries
# (installer/apps.tsv). Started as root (the shell, a portal, xdg-open), it runs the app as the
# ordinary user `enzimos` (uid 5900): no capabilities, no_new_privs, its own home (/home/enzimos) and
# runtime folder. A bug in an app's parsers (a mail, a PDF, a photo) then doesn't get root on the
# phone. Already unprivileged (an app opening another): runs the program as it is.
#
# Way back: `touch /etc/enzimos/apps-as-root` runs the apps as root again, with root's home and
# data (what they saved as enzimos stays in /home/enzimos). Demo mode
# (screen recordings, scratch data under root's home) runs them as root too.
#
# What the user gets (docs/SECURITY.md):
# - shared storage: ~/Pictures, ~/DCIM, … are binds of the folders behind Android's FUSE view
#   (/data/media/0; magisk_module/link-storage.sh), which enzimos reaches through its media_rw group
#   (FUSE itself answers only root, shell and system)
# - the session bus admits enzimos (/etc/dbus-1/session.d/enzimos.conf), PulseAudio's socket is
#   bound into its runtime folder, the shell's enzUI theme is shown read-only in its config
# - no binder and no hardware bridge (below)
# - its data: the first launch copies the apps' folders from root's home (root's stay, for the way
#   back)
U=enzimos
if [ "$(id -u)" != 0 ] || [ -e /etc/enzimos/apps-as-root ] || [ -n "$MAIL_APP_DEMO" ] || ! id -u $U >/dev/null 2>&1; then
  exec "$@"
fi
# Its own mount namespace (the kernel has mount namespaces, only user ones are missing), where
# the shell's hardware bridge is /dev/null: an app can't use the bridge's commands (texts,
# settings, calls) itself; it goes through the phone service (phoned), which asks the user.
# (Android's binder is out of reach in the whole chroot already: its /dev is a non-recursive bind,
# without /dev/binderfs, so /dev/binder & co. point nowhere. Keep that bind non-recursive.)
# The chroot's / isn't a mount point, so unshare can't change the propagation of everything:
# /androidcache is made a slave first (it is shared with Android's own mount), so the bind
# can never leave this namespace; if that fails, nothing is mounted.
# Flatpak's sandboxes take the user's files from the document portal, a FUSE mount the portal
# makes in the mount namespace of the session bus that starts it, which isn't the shell's (the two
# start from separate root sessions, and a mount in the chroot doesn't travel between them): Flatpak
# runs in the bus's namespace (its own copy of it, below)
case ${1##*/} in
  flatpak|enzim-store|enzim-files)
    # (once, before the app's own namespace: from inside that, the bus's would always look like
    # another one, and going back to it would put the mount below into the shell's namespace)
    if [ -z "$ENZUI_BUS_NS" ] && [ -z "$ENZUI_APP_NS" ]; then
      b=$(pgrep -o -f '^dbus-daemon --session --address=unix:path=/tmp/enzimos-mobile-dbus.sock')
      if [ -n "$b" ] && [ "$(readlink /proc/$b/ns/mnt)" != "$(readlink /proc/self/ns/mnt)" ] \
          && [ "$(stat -Lc %d:%i /proc/$b/root/)" = "$(stat -c %d:%i /)" ]; then
        ENZUI_BUS_NS=1 exec nsenter --target "$b" --mount --root --wd="$PWD" -- "$0" "$@"
      fi
    fi
    ;;
esac
if [ -z "$ENZUI_APP_NS" ] && unshare --mount --propagation unchanged true 2>/dev/null; then
  ENZUI_APP_NS=1 exec unshare --mount --propagation unchanged -- "$0" "$@"
fi
if [ -n "$ENZUI_APP_NS" ] && [ -S /androidcache/android-bridge.sock ] && mount --make-rslave /androidcache; then
  mount --bind /dev/null /androidcache/android-bridge.sock
fi
UID_=$(id -u $U); H=/home/$U; R=/run/user/$UID_
# hardware video decoding (GStreamer's msmvidcdec, mfcdec; for Videos and Music): the decoder nodes
# alone, not the camera group's other nodes (again each launch: the ACL goes with a reboot).
# Qualcomm: /dev/video32; Google Tensor: the node named s5p-mfc-dec
# (a node's ACL; where the device filesystem has none, as on Google Tensor phones, the user joins the node's
# Android group instead: on Google Tensor that group owns the video codec nodes only)
grant_node() {
  setfacl -m "u:$U:rw" "$1" 2>/dev/null && return
  g=$(stat -c %g "$1") && [ "$g" -ge 1000 ] || return
  name=$(getent group "$g" | cut -d: -f1)
  [ -n "$name" ] || { name=android_$g; groupadd -g "$g" "$name" 2>/dev/null; }
  id -nG "$U" | grep -qw "$name" || gpasswd -a "$U" "$name" >/dev/null 2>&1
}
[ -c /dev/video32 ] && grant_node /dev/video32
for n in /sys/class/video4linux/video*; do
  [ "$(cat "$n/name" 2>/dev/null)" = s5p-mfc-dec ] && grant_node "/dev/${n##*/}"
done
mkdir -p "$R" && chown $U:$U "$R" && chmod 700 "$R"
mkdir -p "$H" && chown $U:$U "$H" && chmod 750 "$H"
for d in .config .local .local/share .local/state .cache; do
  [ -d "$H/$d" ] || { mkdir -p "$H/$d" && chown $U:$U "$H/$d"; }
done
# the session bus admits enzimos (the shell's bus runs as root; D-Bus admits only its own user
# unless told otherwise). A bus started before this file existed reloads its configuration.
C=/etc/dbus-1/session.d/enzimos.conf
if [ ! -f $C ]; then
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
  [ -n "$DBUS_SESSION_BUS_ADDRESS" ] && dbus-send --session --type=method_call --dest=org.freedesktop.DBus \
    /org/freedesktop/DBus org.freedesktop.DBus.ReloadConfig >/dev/null 2>&1
fi
(
  flock 9
  # the shell's enzUI theme (root's, under a 0750 /root), read-only: the apps follow it live
  T=$H/.config/enzui
  if [ -d /root/.config/enzui ] && ! mountpoint -q "$T"; then
    mkdir -p "$T" && chown $U:$U "$T" && mount --bind /root/.config/enzui "$T" && mount -o remount,bind,ro "$T"
  fi
  # the apps' data from root's home, once per folder (copied: root's stays for the way back). The
  # marker lists what was done; an app switched later gets its folders when it is added here
  M=$H/.local/state/enzimos-migrated
  FIRST=".config/files-app
    .local/share/calendar-app .local/share/enz-calculator .local/share/enz-messages
    .local/share/enzui-remote .local/share/enzui-video .local/share/music-app
    .local/share/reader-app .local/share/text-app .local/share/Trash
    .local/state/enz-photos .local/state/dev.enzim.Calendar .local/state/mail-app
    .local/state/reader-app .local/state/task-manager-app
    .cache/enz-photos .cache/music-app .cache/thumbnails"
  # (an older marker without the list: those folders were copied)
  if [ -e "$M" ] && ! grep -qxF .config/files-app "$M"; then
    for d in $FIRST; do echo "$d"; done >> "$M"
  fi
  for d in $FIRST .local/share/store-app .cache/store-app; do
    grep -qxF "$d" "$M" 2>/dev/null && continue
    if [ -d "/root/$d" ] && [ ! -e "$H/$d" ]; then
      mkdir -p "$H/${d%/*}" && cp -a "/root/$d" "$H/$d" && chown -R $U:$U "$H/$d"
    fi
    echo "$d" >> "$M"
  done
  chown $U:$U "$M"
  # the folders the apps renamed with their programs (enzim-<app>): moved, never over one there
  for pair in files-app=enzim-files store-app=enzim-store task-manager-app=enzim-task-manager \
      terminal-emulator=enzim-terminal text-app=enzim-text mail-app=enzim-mail \
      enz-messages=enzim-messages music-app=enzim-music enz-photos=enzim-photos \
      enz-calculator=enzim-calculator calendar-app=enzim-calendar reader-app=enzim-reader \
      io.github.enzui.Calendar=dev.enzim.Calendar; do
    for d in .config .local/share .local/state .cache; do
      [ -e "$H/$d/${pair%%=*}" ] && [ ! -e "$H/$d/${pair#*=}" ] && mv "$H/$d/${pair%%=*}" "$H/$d/${pair#*=}"
    done
  done
  # sound: PulseAudio (root, anonymous clients allowed) keeps its socket in a root-only /tmp/pulse;
  # the socket is bound into the runtime folder (again each launch: a restarted PulseAudio makes a
  # new socket; apps already running keep their connection)
  if [ -S /tmp/pulse/native ]; then
    mkdir -p "$R/pulse" && chown $U:$U "$R/pulse"
    while umount "$R/pulse/native" 2>/dev/null; do :; done
    touch "$R/pulse/native" && mount --bind /tmp/pulse/native "$R/pulse/native"
  fi
) 9>/run/enzimos-app-launch.lock
# Store installs into the user's own Flatpak installation: the first time, it gets root's
# per-user repositories (name, address and signing key)
if [ "${1##*/}" = enzim-store ] && ! grep -qxF flatpak-remotes "$H/.local/state/enzimos-migrated" 2>/dev/null; then
  flatpak remotes --user --columns=name,url 2>/dev/null | while read -r name url; do
    key=/root/.local/share/flatpak/repo/$name.trustedkeys.gpg
    [ -n "$url" ] || continue
    imp=""
    if [ -f "$key" ] && cp "$key" "$R/.remote-key" && chown $U:$U "$R/.remote-key"; then imp=--gpg-import=$R/.remote-key; fi
    setpriv --reuid=$U --regid=$U --init-groups env -i HOME=$H PATH=/usr/bin \
      flatpak remote-add --user --if-not-exists $imp "$name" "$url" >/dev/null 2>&1
    rm -f "$R/.remote-key"
  done
  echo flatpak-remotes >> "$H/.local/state/enzimos-migrated"
fi
# Flatpak (Store and its apps): enzimOS Mobile's Flatpak remote in the user's installation (once; its
# key is the pinned one: enzimos-mobile-flatpak's copy), and on Adreno phones the Turnip GL extension
# from it (org.freedesktop.Platform.GL.enzimos-turnip: Flathub's Mesa can't reach this GPU), which
# Flatpak installs with an app's runtime and mounts in its sandbox
G=""
case ${1##*/} in
  flatpak|enzim-store|enzim-files)
    if ! grep -qxF enzim-mobile-remote "$H/.local/state/enzimos-migrated" 2>/dev/null \
        && [ -f /usr/local/share/enzimos-mobile/enzim-mobile.flatpakrepo ]; then
      setpriv --reuid=$U --regid=$U --init-groups env -i HOME=$H PATH=/usr/bin \
        flatpak remote-add --user --if-not-exists enzim-mobile /usr/local/share/enzimos-mobile/enzim-mobile.flatpakrepo >/dev/null 2>&1 \
        && { mkdir -p "$H/.local/state"; echo enzim-mobile-remote >> "$H/.local/state/enzimos-migrated"; chown -R $U:$U "$H/.local/state"; }
    fi
    # the desktop portal (root's: its runtime folder is /tmp) finds a sandbox's instance data
    # (which app a process is) in its runtime folder; Flatpak keeps it in the user's
    if [ "$(readlink /tmp/.flatpak)" != "$R/.flatpak" ]; then
      { [ -L /tmp/.flatpak ] || rmdir /tmp/.flatpak 2>/dev/null || [ ! -e /tmp/.flatpak ]; } \
        && rm -f /tmp/.flatpak && ln -s "$R/.flatpak" /tmp/.flatpak
    fi
    if [ -e /dev/kgsl-3d0 ]; then
      G="FLATPAK_GL_DRIVERS=enzimos-turnip:default"
      # (Flatpak takes an app's GL extensions only from the runtime's remote, Flathub: the Turnip
      # extension for every GL branch an installed runtime uses comes from enzimOS Mobile's)
      FP="setpriv --reuid=$U --regid=$U --init-groups env -i HOME=$H PATH=/usr/bin flatpak"
      # (Files only opens documents in installed apps: it doesn't wait for this check at its start)
      have=""
      [ "${1##*/}" = enzim-files ] || have=$($FP list --user --runtime --columns=ref 2>/dev/null)
      for b in $(printf '%s\n' "$have" | sed -n 's#^org\.freedesktop\.Platform\.GL\.default/aarch64/\([0-9.]*\)$#\1#p' | sort -u); do
        printf '%s\n' "$have" | grep -qx "org.freedesktop.Platform.GL.enzimos-turnip/aarch64/$b" \
          || $FP install --user -y --noninteractive enzim-mobile "org.freedesktop.Platform.GL.enzimos-turnip//$b" >/dev/null 2>&1 || true
      done
    fi
    ;;
esac
P=""
[ -S "$R/pulse/native" ] && P="PULSE_SERVER=unix:$R/pulse/native"
# files the user makes are group-writable: in shared storage (group media_rw) Android's apps can
# change and delete them as well as read them
umask 002
# Flatpak apps (and Store and Files, which start them) run in bubblewrap, setuid root here (enzimos-mobile-flatpak:
# the kernel has no user namespaces): they keep the right to gain privileges and the capability
# bounding set; bubblewrap gives the app itself neither. Every other app: no_new_privs, no bounding set
STRICT="--no-new-privs --bounding-set=-all"
case ${1##*/} in flatpak|enzim-store|enzim-files) STRICT="";; esac
# Flatpak's exported .desktop entries and icons live outside /usr/share; without a login shell
# (/etc/profile.d/flatpak.sh) apps, gio and xdg-mime only see /usr/share unless XDG_DATA_DIRS includes them.
DATA_DIRS="$H/.local/share/flatpak/exports/share:/var/lib/flatpak/exports/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
# shellcheck disable=SC2086
exec setpriv --reuid=$U --regid=$U --init-groups $STRICT --inh-caps=-all \
  env -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_STATE_HOME -u XDG_CACHE_HOME -u ENZUI_APP_NS -u ENZUI_BUS_NS \
  HOME=$H USER=$U LOGNAME=$U XDG_RUNTIME_DIR="$R" XDG_DATA_DIRS="$DATA_DIRS" $P $G "$@"
