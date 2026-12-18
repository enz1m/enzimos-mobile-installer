#!/bin/bash
# Push enzimos-mobile into the chroot and restart it; the compositor is restarted too (process restart),
# so a desktop-mode session reconnects (and the apps on the phone, Wayland clients, are closed)
. "$(dirname "$0")/env.sh"
# Preserve service bindings on phones still using the in-host keyguard.
A push "${ENZ_SHELL_TARGET:-$SCRATCH/enzui-aarch64-target}/aarch64-unknown-linux-gnu/release/enzimos-mobile" /data/local/tmp/enzimos-mobile.new >/dev/null || exit 1
# the portals it serves (file chooser window, the portal files xdg-desktop-portal reads)
A push "${ENZ_SHELL_TARGET:-$SCRATCH/enzui-aarch64-target}/aarch64-unknown-linux-gnu/release/enzimos-file-chooser" /data/local/tmp/enzimos-file-chooser.new >/dev/null || exit 1
# the browser's ScreenSaver relay (keeps the screen on while a page plays a video)
A push "${ENZ_SHELL_TARGET:-$SCRATCH/enzui-aarch64-target}/aarch64-unknown-linux-gnu/release/enzimos-screensaver-relay" /data/local/tmp/enzimos-screensaver-relay.new >/dev/null || exit 1
A push "$SHELL_DIR/data/portal/enzimos-mobile.portal" /data/local/tmp/enzimos-mobile.portal >/dev/null || exit 1
A push "$SHELL_DIR/data/portal/enzimos-mobile-portals.conf" /data/local/tmp/enzimos-mobile-portals.conf >/dev/null || exit 1
# the shell's own app icons (Clock, Settings, Phone) next to the enzim icons the apps use
SHELL_ICONS="clock settings phone"
for i in $SHELL_ICONS; do A push "$SHELL_DIR/assets/icons/$i.svg" /data/local/tmp/$i.svg >/dev/null; done
# the keyboard's dictionaries (crates/shell-keyboard/data; unchanged ones are skipped)
A shell "mkdir -p /data/local/tmp/enzimos-keyboard" >/dev/null
A push --sync "$SHELL_DIR"/crates/shell-keyboard/data/*.dict /data/local/tmp/enzimos-keyboard/ >/dev/null || exit 1
# the apps' Secret Service helper the shell starts (oo7; tools/dev/enzimos-secrets.sh)
A push "$ROOT/tools/dev/enzimos-secrets.sh" /data/local/tmp/enzimos-secrets >/dev/null || exit 1
# the move from the names before enzimos (users, folders, state; nothing on a phone that has moved)
A push "$ROOT/installer/update/rename-from-enzui.sh" /data/local/tmp/rename-from-enzui.sh >/dev/null || exit 1
# (dev only: the shell starts unlocked once after the deploy; not for the installer, whose first
# boot must start as a user's phone does)
UNLOCK="touch /data/local/tmp/chrootarch/tmp/enzimos-dev-unlock"
[ "${ENZ_INSTALLER:-0}" = 1 ] && UNLOCK=true
A shell '/debug_ramdisk/su -c "
  # The supervisor checks this file before every relaunch. Let it retire
  # instead of starting another shell before the new compositor takes over.
  rm -f /data/local/tmp/enzimos-shell-supervisor.pid
  killall -9 enzimos-mobile 2>/dev/null; sleep 0.3
  killall -9 phone-shell 2>/dev/null
  mkdir -p /data/local/tmp/chrootarch/usr/local/lib/enzimos-mobile
  mv -f /data/local/tmp/rename-from-enzui.sh /data/local/tmp/chrootarch/usr/local/lib/enzimos-mobile/rename-from-enzui.sh
  chmod 755 /data/local/tmp/chrootarch/usr/local/lib/enzimos-mobile/rename-from-enzui.sh && chown 0:0 /data/local/tmp/chrootarch/usr/local/lib/enzimos-mobile/rename-from-enzui.sh
  mv -f /data/local/tmp/enzimos-mobile.new /data/local/tmp/chrootarch/usr/local/bin/enzimos-mobile
  chmod 755 /data/local/tmp/chrootarch/usr/local/bin/enzimos-mobile && chown 0:0 /data/local/tmp/chrootarch/usr/local/bin/enzimos-mobile
  mv -f /data/local/tmp/enzimos-secrets /data/local/tmp/chrootarch/usr/local/bin/enzimos-secrets
  chmod 755 /data/local/tmp/chrootarch/usr/local/bin/enzimos-secrets && chown 0:0 /data/local/tmp/chrootarch/usr/local/bin/enzimos-secrets
  mv -f /data/local/tmp/enzimos-screensaver-relay.new /data/local/tmp/chrootarch/usr/local/bin/enzimos-screensaver-relay
  chmod 755 /data/local/tmp/chrootarch/usr/local/bin/enzimos-screensaver-relay && chown 0:0 /data/local/tmp/chrootarch/usr/local/bin/enzimos-screensaver-relay
  mv -f /data/local/tmp/enzimos-file-chooser.new /data/local/tmp/chrootarch/usr/local/bin/enzimos-file-chooser
  chmod 755 /data/local/tmp/chrootarch/usr/local/bin/enzimos-file-chooser && chown 0:0 /data/local/tmp/chrootarch/usr/local/bin/enzimos-file-chooser
  P=/data/local/tmp/chrootarch/usr/share/xdg-desktop-portal; mkdir -p \$P/portals
  mv -f /data/local/tmp/enzimos-mobile.portal \$P/portals/enzimos-mobile.portal && mv -f /data/local/tmp/enzimos-mobile-portals.conf \$P/enzimos-mobile-portals.conf
  chmod 644 \$P/portals/enzimos-mobile.portal \$P/enzimos-mobile-portals.conf && chown 0:0 \$P/portals/enzimos-mobile.portal \$P/enzimos-mobile-portals.conf
  # (the portal service reads its backends at start: the next call starts it again)
  # (its process name is cut to 15 characters: found by its program)
  for p in /proc/[0-9]*; do [ \"\$(readlink \$p/exe 2>/dev/null)\" = /data/local/tmp/chrootarch/usr/lib/xdg-desktop-portal ] && kill \${p#/proc/}; done
  chroot /data/local/tmp/chrootarch /usr/local/lib/enzimos-mobile/rename-from-enzui.sh
  K=/data/local/tmp/chrootarch/usr/local/share/enzimos-keyboard; mkdir -p \$K
  cp -f /data/local/tmp/enzimos-keyboard/*.dict \$K/ && chmod 644 \$K/*.dict && chown 0:0 \$K/*.dict
  mkdir -p /data/local/tmp/chrootarch/usr/local/share/enzim-icons
  for i in '"$SHELL_ICONS"'; do mv -f /data/local/tmp/\$i.svg /data/local/tmp/chrootarch/usr/local/share/enzim-icons/\$i.svg; chmod 644 /data/local/tmp/chrootarch/usr/local/share/enzim-icons/\$i.svg && chown 0:0 /data/local/tmp/chrootarch/usr/local/share/enzim-icons/\$i.svg; done
  '"$UNLOCK"'
  kill -9 \$(pidof dev.enzim.mobile) 2>/dev/null; sleep 0.5
  am start -n dev.enzim.mobile/.CompositorActivity >/dev/null
"'
echo deployed shell
