#!/bin/bash
# launch_app.sh <binary> [args]: start a chroot app with enzimos-mobile's environment (Wayland, D-Bus, …)
. "$(dirname "$0")/env.sh"
A shell "/debug_ramdisk/su -c '
P=\$(pgrep -f \"^/usr/local/bin/enzimos-mobile\$\" | head -1); [ -z \"\$P\" ] && P=\$(pgrep -x enzimos-mobile | head -1)
ENVS=\$(tr \"\\0\" \"\\n\" < /proc/\$P/environ | grep -E \"^(WAYLAND_DISPLAY|XDG_RUNTIME_DIR|DBUS_SESSION_BUS_ADDRESS|HOME|PATH|LANG|XDG_[A-Z_]*|GDK_[A-Z_]*|ENZ[A-Z_]*|MESA[A-Z_]*|VN_[A-Z_]*|WGPU[A-Z_]*|LIBGL[A-Z_]*|ICED[A-Z_]*|VK_[A-Z_]*)=\" | tr \"\\n\" \" \")
/system/bin/chroot /data/local/tmp/chrootarch /usr/bin/setsid /usr/bin/env -i \$ENVS DBUS_SESSION_BUS_ADDRESS=unix:path=/tmp/enzimos-mobile-dbus.sock ENZ_FORM_FACTOR=phone $* >/dev/null 2>&1 < /dev/null &
echo launched pid-env-from \$P'"
