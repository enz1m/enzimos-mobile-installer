#!/bin/sh
# rename-from-enzui.sh: moves a phone installed before enzimOS Mobile took its enzimos / enzim names
# (enzui-, phone-shell, enzweb) to the new ones. As root in the Linux system; does nothing on a phone
# that has moved already, so the shell package's install script, the installer and the dev deploy run
# it every time.
#   - the apps' user enzui → enzimos and the browser's enzweb → enzimweb (their uids, so the owners of
#     their files, stay), with their homes
#   - /etc/enzui, /opt/enzui, /usr/local/lib/enzui, /usr/local/share/enzui and the updater's state
#   - each user's shell, keyboard and phone service state (~/.config/enzui-mobile, ~/.config/phone-shell,
#     ~/.local/state/enzui-mobile, ~/.local/share/enzui/keyboard, ~/.config/enzim-phone)
#   - links from the old program names, for the updater and the shell's supervisor from before, which
#     still run during the update that brings the new names (removed by a later release)
set -u
PATH=/usr/local/sbin:/usr/local/bin:/usr/bin:/usr/sbin
# (a phone that has the old names: only then the links from the old program names at the end)
OLD=0
getent passwd enzui >/dev/null && OLD=1
for p in /etc/enzui /opt/enzui /usr/local/lib/enzui /usr/local/share/enzui /var/lib/enzui-update /home/enzui; do
  [ -e $p ] && OLD=1
done

rename_user() {  # <old> <new>
  getent passwd "$1" >/dev/null || return 0
  getent passwd "$2" >/dev/null && return 0
  # (usermod refuses a user with processes)
  pkill -KILL -u "$1" 2>/dev/null
  i=0; while pgrep -u "$1" >/dev/null 2>&1 && [ $i -lt 20 ]; do sleep 0.2; i=$((i + 1)); done
  if [ -d "/home/$1" ] && [ ! -e "/home/$2" ]; then
    usermod -l "$2" -d "/home/$2" -m "$1" || return 1
  else
    usermod -l "$2" -d "/home/$2" "$1" || return 1
  fi
  getent group "$1" >/dev/null && ! getent group "$2" >/dev/null && groupmod -n "$2" "$1"
  echo "renamed the user $1 to $2"
}

# the contents of folder <old> into <new> (never over what <new> has), then <old> if it is empty
merge() {  # <old> <new>
  [ -d "$1" ] && [ ! -L "$1" ] || return 0
  if [ ! -e "$2" ]; then
    mkdir -p "$(dirname "$2")" && mv "$1" "$2" && echo "moved $1 to $2"
    return 0
  fi
  for f in "$1"/* "$1"/.[!.]*; do
    [ -e "$f" ] || [ -L "$f" ] || continue
    if [ ! -e "$2/${f##*/}" ]; then
      mv "$f" "$2/"
    elif [ -d "$f" ] && [ ! -L "$f" ] && [ -d "$2/${f##*/}" ]; then
      merge "$f" "$2/${f##*/}" >/dev/null
    fi
  done
  rmdir "$1" 2>/dev/null && echo "merged $1 into $2"
  return 0
}

move() {  # <old file> <new file>
  [ -e "$1" ] && [ ! -e "$2" ] && mkdir -p "$(dirname "$2")" && mv "$1" "$2"
  return 0
}

rename_user enzui enzimos
rename_user enzweb enzimweb
# The old homes as links to the new ones: apps keep absolute paths in their data (a music library's
# folders, the photo catalog, pinned folders), which then still lead to the same files
for pair in enzui:enzimos enzweb:enzimweb; do
  old=/home/${pair%%:*} new=/home/${pair#*:}
  [ -d "$new" ] || continue
  [ -d "$old" ] && [ ! -L "$old" ] && merge "$old" "$new"
  [ $OLD = 1 ] && ! [ -e "$old" ] && ! [ -L "$old" ] && ln -s "${pair#*:}" "$old"
done

# The system folders' files that belong to a package stay where they are: pacman removes them with
# the package its new one replaces. Copies an earlier run moved before that package was replaced go
# (they would stand in the way of the new package's files)
OWNED=$(pacman -Qlq 2>/dev/null | grep -E '^/(etc/enzui|opt/enzui|usr/local/lib/enzui|usr/local/share/enzui)/[^/]' | grep -v '/$')
for old in $OWNED; do
  case $old in
    /etc/enzui/*) new=/etc/enzimos/${old#/etc/enzui/};;
    /opt/enzui/*) new=/opt/enzimos-mobile/${old#/opt/enzui/};;
    /usr/local/lib/enzui/*) new=/usr/local/lib/enzimos-mobile/${old#/usr/local/lib/enzui/};;
    /usr/local/share/enzui/*) new=/usr/local/share/enzimos-mobile/${old#/usr/local/share/enzui/};;
  esac
  [ -f "$new" ] && ! pacman -Qqo "$new" >/dev/null 2>&1 && rm -f "$new"
done
merge_system() {  # <old> <new>: merge, leaving a package's files
  [ -d "$1" ] && [ ! -L "$1" ] || return 0
  find "$1" -depth -mindepth 1 | while read -r f; do
    rel=${f#"$1"/}
    if [ -d "$f" ] && [ ! -L "$f" ]; then
      rmdir "$f" 2>/dev/null
    elif ! printf '%s\n' "$OWNED" | grep -qxF "$f" && [ ! -e "$2/$rel" ]; then
      mkdir -p "$(dirname "$2/$rel")" && mv "$f" "$2/$rel"
    fi
  done
  rmdir "$1" 2>/dev/null && echo "merged $1 into $2"
  return 0
}
merge_system /etc/enzui /etc/enzimos
merge_system /opt/enzui /opt/enzimos-mobile
merge_system /usr/local/lib/enzui /usr/local/lib/enzimos-mobile
merge_system /usr/local/share/enzui /usr/local/share/enzimos-mobile
# Flatpak's statx helper, preloaded into every program (/etc/ld.so.preload): under its new name and path
L=/usr/local/lib/enzimos-mobile
move $L/libenzui-statx-mntid.so $L/libenzimos-statx-mntid.so
if grep -q 'libenzui-statx-mntid' /etc/ld.so.preload 2>/dev/null && [ -f $L/libenzimos-statx-mntid.so ]; then
  sed -i "s|[^ ]*libenzui-statx-mntid[.]so|$L/libenzimos-statx-mntid.so|" /etc/ld.so.preload
fi
merge /var/lib/enzui-update /var/lib/enzimos-update
move /var/log/enzui-update.log /var/log/enzimos-update.log
# programs started by path from system files: the session bus's service overrides (Flatpak's helpers
# and portals as the apps' user), the GPU probe
for f in /usr/local/share/dbus-1/services/*.service; do
  [ -f "$f" ] && [ -x /usr/local/lib/enzimos-mobile/flatpak-as-apps-user ] && grep -q '/usr/local/lib/enzui/' "$f" \
    && sed -i 's|/usr/local/lib/enzui/|/usr/local/lib/enzimos-mobile/|g' "$f"
done
move /usr/local/lib/enzimos-mobile/enz-vkprobe /usr/local/lib/enzimos-mobile/enzimos-vkprobe
# (and the helper that runs them as the apps' user, when it came with the folder: a package brings
# its new copy)
for F in /usr/local/lib/enzimos-mobile/flatpak-as-apps-user /usr/local/lib/enzui/flatpak-as-apps-user; do
  [ -f $F ] && grep -q '^U=enzui$' $F && sed -i 's/^U=enzui$/U=enzimos/' $F
done
# the apps' permission on the shell's session bus, under the user's new name (only when moving a
# phone: on a new one enzimos-app-launch writes it at the first app start, and tells the bus)
C=/etc/dbus-1/session.d/enzimos.conf
if [ $OLD = 1 ] && getent passwd enzimos >/dev/null && [ ! -f $C ]; then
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
  # (a running bus reads it now)
  [ -S /tmp/enzimos-mobile-dbus.sock ] && dbus-send --bus=unix:path=/tmp/enzimos-mobile-dbus.sock \
    --type=method_call --dest=org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus.ReloadConfig >/dev/null 2>&1
fi
rm -f /etc/dbus-1/session.d/enzui.conf

for h in /root /home/enzimos /home/enzimweb /home/alarm; do
  [ -d "$h" ] || continue
  owner=$(stat -c %u:%g "$h")
  merge "$h/.config/enzui-mobile" "$h/.config/enzimos-mobile"
  merge "$h/.config/phone-shell" "$h/.config/enzimos-mobile"
  merge "$h/.local/state/enzui-mobile" "$h/.local/state/enzimos-mobile"
  merge "$h/.local/share/enzui/keyboard" "$h/.local/share/enzimos-mobile/keyboard"
  rmdir "$h/.local/share/enzui" 2>/dev/null
  merge "$h/.config/enzim-phone" "$h/.config/enzimos-phone"
  [ -f "$h/.config/gtk-3.0/bookmarks" ] && sed -i 's|file:///home/enzui/|file:///home/enzimos/|g' "$h/.config/gtk-3.0/bookmarks"
  move "$h/.local/state/enzui-migrated" "$h/.local/state/enzimos-migrated"
  for d in "$h/.config/enzimos-mobile" "$h/.local/state/enzimos-mobile" "$h/.local/share/enzimos-mobile" \
           "$h/.config/enzimos-phone" "$h/.local/state/enzimos-migrated"; do
    [ -e "$d" ] && chown "$owner" "$d"
  done
done

merge /usr/local/share/enzui-keyboard /usr/local/share/enzimos-keyboard
# files whose new names are installed beside them (the portal backend, the fonts' rules)
for pair in /usr/share/xdg-desktop-portal/portals/enzui-phone.portal:/usr/share/xdg-desktop-portal/portals/enzimos-mobile.portal \
    /usr/share/xdg-desktop-portal/enzui-phone-portals.conf:/usr/share/xdg-desktop-portal/enzimos-mobile-portals.conf \
    /etc/fonts/conf.d/60-enzui-fonts.conf:/etc/fonts/conf.d/60-enzimos-fonts.conf; do
  [ -e "${pair#*:}" ] && [ -f "${pair%%:*}" ] && ! pacman -Qqo "${pair%%:*}" >/dev/null 2>&1 && rm -f "${pair%%:*}"
done

# programs installed from a computer under their old names (a package's go with the package), once
# the new one is there
B=/usr/local/bin
for pair in enzim-phoned:enzimos-phoned enzui-sudo:enzimos-sudo enzui-link:enzimos-link \
    enzui-quickshare:enzimos-quickshare enzui-dav:enzimos-dav enzui-confine:enzimos-confine \
    enzui-android-open:enzimos-android-open enzui-file-chooser:enzimos-file-chooser \
    enzui-screensaver-relay:enzimos-screensaver-relay enzui-app-launch:enzimos-app-launch \
    enzui-keyring:enzimos-secrets enzui-flatpak-apps:enzimos-flatpak-apps \
    enzui-screenrecord:enzimos-screenrecord phone-shell:enzimos-mobile enzui-update:enzimos-update; do
  old=$B/${pair%%:*} new=$B/${pair#*:}
  [ -e "$new" ] && [ -f "$old" ] && [ ! -L "$old" ] && ! pacman -Qqo "$old" >/dev/null 2>&1 && rm -f "$old"
done
[ "$(readlink $B/sudo 2>/dev/null)" = enzui-sudo ] && [ -e $B/enzimos-sudo ] && ln -sfn enzimos-sudo $B/sudo

# the programs' old names, for the update that brings the new ones: the updater and the shell's
# supervisor from before run them until the Android app is replaced
if [ $OLD = 1 ]; then
  [ -e $B/enzimos-update ] && [ ! -e $B/enzui-update ] && ln -s enzimos-update $B/enzui-update
  [ -e $B/enzimos-mobile ] && [ ! -e $B/phone-shell ] && ln -s enzimos-mobile $B/phone-shell
fi
exit 0
