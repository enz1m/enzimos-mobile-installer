#!/system/bin/sh
# Runs ON THE PHONE as root: stop the fake MPRIS player started by mpris.sh.
for p in $(pidof python3); do grep -q fake_mpris /proc/$p/cmdline && kill $p; done
