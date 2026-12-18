#!/bin/bash
# Put the enzimOS desktop shell into the phone's chroot (/opt/enzimos-shell) for desktop mode:
# the cross-built binaries (build_desktop_shell.sh), its config and assets, and phone-desktop.lua
# (its compositor configuration with the monitor the phone gives it).
#   desktop/displaylink/install_desktop_shell.sh [shell checkout]
set -euo pipefail
cd "$(dirname "$0")/../.."
. tools/dev/env.sh
SRC=${1:-$DESKTOP_SHELL_DIR}
BIN=${ENZ_DESKTOP_TARGET:-$SCRATCH/enzimos-shell-aarch64-target}/aarch64-unknown-linux-gnu/release
D=/data/local/tmp/chrootarch/opt/enzimos-shell
# packages: Hyprland (its libraries serve the enzimOS build too, and it is the fallback compositor;
# libheif: the enzimOS build links it, Arch's Hyprland no longer pulls it in),
# fuzzel (launcher), mako (notification banners). mako must never be started by D-Bus activation:
# on the phone's own bus it would take org.freedesktop.Notifications from the phone shell
cat > "$SCRATCH/desktop-packages.sh" <<'PKG'
C=/data/local/tmp/chrootarch
chroot $C /usr/bin/env -i PATH=/usr/bin HOME=/root pacman -S --needed --noconfirm hyprland libheif fuzzel mako wl-clipboard grim slurp wf-recorder >/dev/null
chroot $C /usr/bin/env -i PATH=/usr/bin HOME=/root pacman -Scc --noconfirm >/dev/null 2>&1
grep -q fr.emersion.mako.service $C/etc/pacman.conf || sed -i 's|^\[options\]|[options]\nNoExtract = usr/share/dbus-1/services/fr.emersion.mako.service|' $C/etc/pacman.conf
rm -f $C/usr/share/dbus-1/services/fr.emersion.mako.service
PKG
A push "$SCRATCH/desktop-packages.sh" /data/local/tmp/desktop-packages.sh >/dev/null
SU "sh /data/local/tmp/desktop-packages.sh && rm /data/local/tmp/desktop-packages.sh"
# the wallpaper worker (it shows the desktop's Settings choice, the bundled stills too), and the
# live wallpapers' scenes when the enzwall submodule is there
LIVE="scripts/run-wallpaper scripts/start-shell-platform"
[ -d "$SRC/enzwall/scenes" ] && LIVE="$LIVE enzwall/scenes"
tar -C "$SRC" -czf "$SCRATCH/enzimos-shell-data.tgz" config assets $LIVE
A push "$SCRATCH/enzimos-shell-data.tgz" /data/local/tmp/esd.tgz >/dev/null
A push desktop/displaylink/phone-desktop.lua /data/local/tmp/phone-desktop.lua >/dev/null
A push desktop/displaylink/fuzzel.ini /data/local/tmp/fuzzel.ini >/dev/null
A push desktop/displaylink/mako.conf /data/local/tmp/mako.conf >/dev/null
A push desktop/displaylink/launch-desktop-app /data/local/tmp/launch-desktop-app >/dev/null
A push desktop/displaylink/phone-apps /data/local/tmp/phone-apps >/dev/null
# the session script (the phone's stand-in for the platform launcher) and its receipt writer; renamed into
# place, never written over (a running sh reads its script as it goes)
A push desktop/displaylink/desktop-session.sh /data/local/tmp/desktop-session.sh.new >/dev/null
A push desktop/displaylink/phone-session-receipts /data/local/tmp/phone-session-receipts.new >/dev/null
# the desktop's lock opens with the phone's PIN (PAM service enzimos-lock → phone-pin-check → the phone shell)
A push desktop/displaylink/phone-pin-check /data/local/tmp/phone-pin-check.new >/dev/null
A push desktop/displaylink/pam-enzimos-lock /data/local/tmp/pam-enzimos-lock.new >/dev/null
SU "mkdir -p /data/local/tmp/chrootarch/opt/displaylink && chmod 755 /data/local/tmp/desktop-session.sh.new /data/local/tmp/phone-session-receipts.new && mv /data/local/tmp/desktop-session.sh.new /data/local/tmp/chrootarch/opt/displaylink/desktop-session.sh && mv /data/local/tmp/phone-session-receipts.new /data/local/tmp/chrootarch/opt/displaylink/phone-session-receipts"
SU "chmod 755 /data/local/tmp/phone-pin-check.new && mv /data/local/tmp/phone-pin-check.new /data/local/tmp/chrootarch/opt/displaylink/phone-pin-check && chmod 644 /data/local/tmp/pam-enzimos-lock.new && chown 0:0 /data/local/tmp/pam-enzimos-lock.new && mv /data/local/tmp/pam-enzimos-lock.new /data/local/tmp/chrootarch/etc/pam.d/enzimos-lock && rm -f /data/local/tmp/chrootarch/etc/pam.d/enzui-lock"
mv_cmd="mkdir -p $D/bin && cd $D && tar xzf /data/local/tmp/esd.tgz && mv /data/local/tmp/phone-desktop.lua config/ && rm /data/local/tmp/esd.tgz && mkdir -p /data/local/tmp/chrootarch/home/alarm/.config/fuzzel && mv /data/local/tmp/fuzzel.ini /data/local/tmp/chrootarch/home/alarm/.config/fuzzel/ && mkdir -p /data/local/tmp/chrootarch/home/alarm/.config/mako && mv /data/local/tmp/mako.conf /data/local/tmp/chrootarch/home/alarm/.config/mako/config && chown -R 1000:1000 /data/local/tmp/chrootarch/home/alarm/.config"
for b in enzimos-shell enzimos-settings enzimos-shell-command enzimos-desktop-frame enzimos-wallpaper enzimos-idle-inhibit enzimos-maximize-preview enzimos-lock enzwall; do
    [ -f "$BIN/$b" ] || continue
    A push "$BIN/$b" /data/local/tmp/$b >/dev/null
    # (beside the old one, then renamed into place: a running binary can't be written over)
    mv_cmd="$mv_cmd && mv /data/local/tmp/$b $D/bin/.$b.new && mv -f $D/bin/.$b.new $D/bin/$b"
done
# the shell's app catalog looks for its apps in .build/apps/bin: the phone's builds (same names)
APPS="enzim-files enzim-text enzim-terminal enzim-task-manager"
mv_cmd="$mv_cmd && mkdir -p $D/.build/apps/bin $D/scripts && mv /data/local/tmp/launch-desktop-app /data/local/tmp/phone-apps $D/scripts/ && chmod 755 $D/scripts/launch-desktop-app $D/scripts/phone-apps"
for a in $APPS; do mv_cmd="$mv_cmd && ln -sfn /usr/local/bin/$a $D/.build/apps/bin/$a"; done
# (the links from before the apps took their enzim- names)
mv_cmd="$mv_cmd && rm -f $D/.build/apps/bin/files-app $D/.build/apps/bin/text-app $D/.build/apps/bin/terminal-emulator $D/.build/apps/bin/task-manager-app"
SU "$mv_cmd && chmod 755 $D/bin/* && chown -R 1000:1000 $D && ls $D/bin"
echo "installed: desktop mode starts the desktop shell when a monitor appears"
