#!/system/bin/sh
# Runs ON THE PHONE as root: post a test notification on the shell's session bus
# (gdbus: glib2 is always in the chroot; libnotify's notify-send isn't)
chroot /data/local/tmp/chrootarch /usr/bin/env -i PATH=/usr/bin DBUS_SESSION_BUS_ADDRESS=unix:path=/tmp/enzimos-mobile-dbus.sock \
    gdbus call --session --dest org.freedesktop.Notifications --object-path /org/freedesktop/Notifications \
    --method org.freedesktop.Notifications.Notify Terminal 0 utilities-terminal "Build finished" "enzimos-mobile compiled in 12.4 s" "[]" "{}" 5000
