#!/bin/bash
# Install enzim-phoned + its D-Bus activation file into the chroot, enzui-sudo (as `sudo` in
# /usr/local/bin: the ordinary user's administrator commands, asked on screen; phoned/admin.rs) and
# enzui-android-open with its desktop entry (links for Android apps), enzui-link (Phone Link),
# enzui-quickshare (Quick Share with Android phones) and enzui-dav (contacts and calendars sync): the
# shell starts them again.
# A running phoned is replaced (it is restarted by D-Bus on the next call).
. "$(dirname "$0")/env.sh"
bash "$ROOT/tools/dev/deploy_confine.sh" || exit 1
A push "$SCRATCH/enzim-services-target/aarch64-unknown-linux-gnu/release/enzim-phoned" /data/local/tmp/enzim-phoned.new >/dev/null || exit 1
A push "$SCRATCH/enzim-services-target/aarch64-unknown-linux-gnu/release/enzui-sudo" /data/local/tmp/enzui-sudo.new >/dev/null || exit 1
A push "$SCRATCH/enzim-services-target/aarch64-unknown-linux-gnu/release/enzui-link" /data/local/tmp/enzui-link.new >/dev/null || exit 1
A push "$SCRATCH/enzim-services-target/aarch64-unknown-linux-gnu/release/enzui-quickshare" /data/local/tmp/enzui-quickshare.new >/dev/null || exit 1
A push "$SCRATCH/enzim-services-target/aarch64-unknown-linux-gnu/release/enzui-dav" /data/local/tmp/enzui-dav.new >/dev/null || exit 1
A push "$SHELL_DIR/services/enzim-phone/dbus/dev.enzim.Phone1.service" /data/local/tmp/dev.enzim.Phone1.service >/dev/null || exit 1
A push "$SHELL_DIR/services/enzim-phone/data/enzui-android-open" /data/local/tmp/enzui-android-open >/dev/null || exit 1
A push "$SHELL_DIR/services/enzim-phone/data/dev.enzim.AndroidApps.desktop" /data/local/tmp/dev.enzim.AndroidApps.desktop >/dev/null || exit 1
A shell '/debug_ramdisk/su -c "
  R=/data/local/tmp/chrootarch
  mv -f /data/local/tmp/enzim-phoned.new \$R/usr/local/bin/enzim-phoned && chmod 755 \$R/usr/local/bin/enzim-phoned && chown 0:0 \$R/usr/local/bin/enzim-phoned
  mv -f /data/local/tmp/enzui-sudo.new \$R/usr/local/bin/enzui-sudo && chmod 755 \$R/usr/local/bin/enzui-sudo && chown 0:0 \$R/usr/local/bin/enzui-sudo && ln -sfn enzui-sudo \$R/usr/local/bin/sudo
  mv -f /data/local/tmp/dev.enzim.Phone1.service \$R/usr/share/dbus-1/services/dev.enzim.Phone1.service && chmod 644 \$R/usr/share/dbus-1/services/dev.enzim.Phone1.service && chown 0:0 \$R/usr/share/dbus-1/services/dev.enzim.Phone1.service
  mv -f /data/local/tmp/enzui-android-open \$R/usr/local/bin/enzui-android-open && chmod 755 \$R/usr/local/bin/enzui-android-open && chown 0:0 \$R/usr/local/bin/enzui-android-open
  mv -f /data/local/tmp/dev.enzim.AndroidApps.desktop \$R/usr/share/applications/dev.enzim.AndroidApps.desktop && chmod 644 \$R/usr/share/applications/dev.enzim.AndroidApps.desktop && chown 0:0 \$R/usr/share/applications/dev.enzim.AndroidApps.desktop
  rm -f \$R/usr/share/dbus-1/services/org.enzim*.Phone.service \$R/usr/share/applications/org.enzim*.AndroidApps.desktop  # (their names before dev.enzim)
  mv -f /data/local/tmp/enzui-link.new \$R/usr/local/bin/enzui-link && chmod 755 \$R/usr/local/bin/enzui-link && chown 0:0 \$R/usr/local/bin/enzui-link
  killall enzui-link 2>/dev/null
  mv -f /data/local/tmp/enzui-quickshare.new \$R/usr/local/bin/enzui-quickshare && chmod 755 \$R/usr/local/bin/enzui-quickshare && chown 0:0 \$R/usr/local/bin/enzui-quickshare
  killall enzui-quickshare 2>/dev/null
  mv -f /data/local/tmp/enzui-dav.new \$R/usr/local/bin/enzui-dav && chmod 755 \$R/usr/local/bin/enzui-dav && chown 0:0 \$R/usr/local/bin/enzui-dav
  killall enzui-dav 2>/dev/null
  chroot \$R /usr/bin/update-desktop-database -q /usr/share/applications 2>/dev/null
  killall enzim-phoned 2>/dev/null; true
"'
echo deployed services
