#!/bin/bash
# Install enzim-phoned + its D-Bus activation file into the chroot, and enzui-sudo (as `sudo` in
# /usr/local/bin: the ordinary user's administrator commands, asked on screen; phoned/admin.rs).
# A running phoned is replaced (it is restarted by D-Bus on the next call).
. "$(dirname "$0")/env.sh"
A push "$SCRATCH/enzim-services-target/aarch64-unknown-linux-gnu/release/enzim-phoned" /data/local/tmp/enzim-phoned.new >/dev/null || exit 1
A push "$SCRATCH/enzim-services-target/aarch64-unknown-linux-gnu/release/enzui-sudo" /data/local/tmp/enzui-sudo.new >/dev/null || exit 1
A push "$SHELL_DIR/services/enzim-phone/dbus/org.enzim.Phone.service" /data/local/tmp/org.enzim.Phone.service >/dev/null || exit 1
A shell '/debug_ramdisk/su -c "
  R=/data/local/tmp/chrootarch
  mv -f /data/local/tmp/enzim-phoned.new \$R/usr/local/bin/enzim-phoned && chmod 755 \$R/usr/local/bin/enzim-phoned && chown 0:0 \$R/usr/local/bin/enzim-phoned
  mv -f /data/local/tmp/enzui-sudo.new \$R/usr/local/bin/enzui-sudo && chmod 755 \$R/usr/local/bin/enzui-sudo && chown 0:0 \$R/usr/local/bin/enzui-sudo && ln -sfn enzui-sudo \$R/usr/local/bin/sudo
  mv -f /data/local/tmp/org.enzim.Phone.service \$R/usr/share/dbus-1/services/org.enzim.Phone.service && chmod 644 \$R/usr/share/dbus-1/services/org.enzim.Phone.service && chown 0:0 \$R/usr/share/dbus-1/services/org.enzim.Phone.service
  killall enzim-phoned 2>/dev/null; true
"'
echo deployed services
