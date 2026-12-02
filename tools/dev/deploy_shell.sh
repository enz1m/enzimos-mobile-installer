#!/bin/bash
# Push phone-shell into the chroot and restart it; the compositor is restarted too (am force-stop / start),
# so a desktop-mode session reconnects (and the apps on the phone, Wayland clients, are closed)
. "$(dirname "$0")/env.sh"
A push "$SCRATCH/enzui-aarch64-target/aarch64-unknown-linux-gnu/release/phone-shell" /data/local/tmp/phone-shell.new >/dev/null || exit 1
# the shell's own app icons (Clock, Settings, Phone) next to the enzim icons the apps use
SHELL_ICONS="clock settings phone"
for i in $SHELL_ICONS; do A push "$SHELL_DIR/assets/icons/$i.svg" /data/local/tmp/$i.svg >/dev/null; done
# the apps' Secret Service helper the shell starts (oo7; tools/dev/enzui-keyring.sh)
A push "$ROOT/tools/dev/enzui-keyring.sh" /data/local/tmp/enzui-keyring >/dev/null || exit 1
# (dev only: the shell starts unlocked once after the deploy; not for the installer, whose first
# boot must start as a user's phone does)
UNLOCK="touch /data/local/tmp/chrootarch/tmp/enzui-dev-unlock"
[ "${ENZ_INSTALLER:-0}" = 1 ] && UNLOCK=true
A shell '/debug_ramdisk/su -c "
  '"$UNLOCK"'
  killall -9 phone-shell 2>/dev/null; sleep 0.3
  mv -f /data/local/tmp/phone-shell.new /data/local/tmp/chrootarch/usr/local/bin/phone-shell
  chmod 755 /data/local/tmp/chrootarch/usr/local/bin/phone-shell && chown 0:0 /data/local/tmp/chrootarch/usr/local/bin/phone-shell
  mv -f /data/local/tmp/enzui-keyring /data/local/tmp/chrootarch/usr/local/bin/enzui-keyring
  chmod 755 /data/local/tmp/chrootarch/usr/local/bin/enzui-keyring && chown 0:0 /data/local/tmp/chrootarch/usr/local/bin/enzui-keyring
  mkdir -p /data/local/tmp/chrootarch/usr/local/share/enzim-icons
  for i in '"$SHELL_ICONS"'; do mv -f /data/local/tmp/\$i.svg /data/local/tmp/chrootarch/usr/local/share/enzim-icons/\$i.svg; chmod 644 /data/local/tmp/chrootarch/usr/local/share/enzim-icons/\$i.svg && chown 0:0 /data/local/tmp/chrootarch/usr/local/share/enzim-icons/\$i.svg; done
  am force-stop com.example.compositorapp; sleep 0.5
  am start -n com.example.compositorapp/.CompositorActivity >/dev/null
"'
echo deployed shell
