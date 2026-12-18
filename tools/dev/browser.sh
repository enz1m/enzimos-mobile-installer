#!/bin/bash
# browser.sh [url]: restart the sandboxed browser (as enzimos-mobile would start it, through
# enzim-browser-launch) on [url] and wait until it is up; its output goes to the chroot's
# /tmp/browser.log. Avoid `&` in URLs (the su -c quoting). Wakes the screen first (key event only).
. "$(dirname "$0")/env.sh"
D="$(dirname "$0")"
bash "$D/awake.sh" >/dev/null 2>&1 || { bash "$D/wake.sh" >/dev/null 2>&1; sleep 4; }
A shell "/debug_ramdisk/su -c 'pkill -x enzim-browser; for i in 1 2 3 4 5 6 7 8 9 10; do pgrep -x enzim-browser >/dev/null || break; sleep 0.5; done; pkill -9 -x enzim-browser; true'"
sleep 1
A shell "/debug_ramdisk/su -c '
P=\$(pgrep -x enzimos-mobile | head -1)
ENVS=\$(tr \"\\0\" \"\\n\" < /proc/\$P/environ | grep -E \"^(WAYLAND_DISPLAY|XDG_RUNTIME_DIR|HOME|PATH|LANG|XDG_[A-Z_]*|ENZ[A-Z_]*|MESA[A-Z_]*|WGPU[A-Z_]*|LIBGL[A-Z_]*|ICED[A-Z_]*|VK_[A-Z_]*)=\" | tr \"\\n\" \" \")
/system/bin/chroot /data/local/tmp/chrootarch /usr/bin/setsid /usr/bin/env -i \$ENVS ENZ_FORM_FACTOR=phone /usr/local/bin/enzim-browser-launch $1 > /data/local/tmp/chrootarch/tmp/browser.log 2>&1 < /dev/null &
echo started'" >/dev/null
sleep 14
bash "$D/awake.sh" >/dev/null 2>&1 && A shell input keyevent 224
A shell "/debug_ramdisk/su -c 'pgrep -x enzim-browser >/dev/null && echo UP || echo DOWN'"
