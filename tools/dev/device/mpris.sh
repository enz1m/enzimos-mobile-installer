#!/system/bin/sh
# Runs ON THE PHONE as root: start a fake MPRIS media player (tools/dev/fake_mpris.py, pushed to
# the chroot's /tmp first) to test Now Playing / media controls. Stop it with killmpris.sh.
nohup /system/bin/chroot /data/local/tmp/chrootarch /usr/bin/env -i PATH=/usr/bin DBUS_SESSION_BUS_ADDRESS=unix:path=/tmp/enzimos-mobile-dbus.sock python3 /tmp/fake_mpris.py >/data/local/tmp/mpris.log 2>&1 </dev/null &
