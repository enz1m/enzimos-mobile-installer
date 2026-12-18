#!/bin/bash
# Install enzimos-phoned + its D-Bus activation file into the chroot, enzimos-sudo (as `sudo` in
# /usr/local/bin: the ordinary user's administrator commands, asked on screen; phoned/admin.rs) and
# enzimos-android-open with its desktop entry (links for Android apps), enzimos-link (Phone Link),
# enzimos-quickshare (Quick Share with Android phones) and enzimos-dav (contacts and calendars sync): the
# shell starts them again.
# A running phoned is replaced (it is restarted by D-Bus on the next call).
. "$(dirname "$0")/env.sh"
bash "$ROOT/tools/dev/deploy_confine.sh" || exit 1
A push "$SCRATCH/enzim-services-target/aarch64-unknown-linux-gnu/release/enzimos-phoned" /data/local/tmp/enzimos-phoned.new >/dev/null || exit 1
A push "$SCRATCH/enzim-services-target/aarch64-unknown-linux-gnu/release/enzimos-sudo" /data/local/tmp/enzimos-sudo.new >/dev/null || exit 1
A push "$SCRATCH/enzim-services-target/aarch64-unknown-linux-gnu/release/enzimos-link" /data/local/tmp/enzimos-link.new >/dev/null || exit 1
A push "$SCRATCH/enzim-services-target/aarch64-unknown-linux-gnu/release/enzimos-quickshare" /data/local/tmp/enzimos-quickshare.new >/dev/null || exit 1
A push "$SCRATCH/enzim-services-target/aarch64-unknown-linux-gnu/release/enzimos-dav" /data/local/tmp/enzimos-dav.new >/dev/null || exit 1
A push "$SHELL_DIR/services/enzimos-phone/dbus/dev.enzim.Phone1.service" /data/local/tmp/dev.enzim.Phone1.service >/dev/null || exit 1
A push "$SHELL_DIR/services/enzimos-phone/data/enzimos-android-open" /data/local/tmp/enzimos-android-open >/dev/null || exit 1
A push "$SHELL_DIR/services/enzimos-phone/data/dev.enzim.AndroidApps.desktop" /data/local/tmp/dev.enzim.AndroidApps.desktop >/dev/null || exit 1
A shell '/debug_ramdisk/su -c "
  R=/data/local/tmp/chrootarch
  mv -f /data/local/tmp/enzimos-phoned.new \$R/usr/local/bin/enzimos-phoned && chmod 755 \$R/usr/local/bin/enzimos-phoned && chown 0:0 \$R/usr/local/bin/enzimos-phoned
  mv -f /data/local/tmp/enzimos-sudo.new \$R/usr/local/bin/enzimos-sudo && chmod 755 \$R/usr/local/bin/enzimos-sudo && chown 0:0 \$R/usr/local/bin/enzimos-sudo && ln -sfn enzimos-sudo \$R/usr/local/bin/sudo
  mv -f /data/local/tmp/dev.enzim.Phone1.service \$R/usr/share/dbus-1/services/dev.enzim.Phone1.service && chmod 644 \$R/usr/share/dbus-1/services/dev.enzim.Phone1.service && chown 0:0 \$R/usr/share/dbus-1/services/dev.enzim.Phone1.service
  mv -f /data/local/tmp/enzimos-android-open \$R/usr/local/bin/enzimos-android-open && chmod 755 \$R/usr/local/bin/enzimos-android-open && chown 0:0 \$R/usr/local/bin/enzimos-android-open
  mv -f /data/local/tmp/dev.enzim.AndroidApps.desktop \$R/usr/share/applications/dev.enzim.AndroidApps.desktop && chmod 644 \$R/usr/share/applications/dev.enzim.AndroidApps.desktop && chown 0:0 \$R/usr/share/applications/dev.enzim.AndroidApps.desktop
  rm -f \$R/usr/share/dbus-1/services/org.enzim*.Phone.service \$R/usr/share/applications/org.enzim*.AndroidApps.desktop  # (their names before dev.enzim)
  mv -f /data/local/tmp/enzimos-link.new \$R/usr/local/bin/enzimos-link && chmod 755 \$R/usr/local/bin/enzimos-link && chown 0:0 \$R/usr/local/bin/enzimos-link
  killall enzimos-link 2>/dev/null
  mv -f /data/local/tmp/enzimos-quickshare.new \$R/usr/local/bin/enzimos-quickshare && chmod 755 \$R/usr/local/bin/enzimos-quickshare && chown 0:0 \$R/usr/local/bin/enzimos-quickshare
  killall enzimos-quickshare 2>/dev/null
  mv -f /data/local/tmp/enzimos-dav.new \$R/usr/local/bin/enzimos-dav && chmod 755 \$R/usr/local/bin/enzimos-dav && chown 0:0 \$R/usr/local/bin/enzimos-dav
  killall enzimos-dav 2>/dev/null
  chroot \$R /usr/bin/update-desktop-database -q /usr/share/applications 2>/dev/null
  killall enzimos-phoned 2>/dev/null; true
"'
echo deployed services
