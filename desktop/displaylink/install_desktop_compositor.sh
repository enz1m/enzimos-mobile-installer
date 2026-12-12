#!/usr/bin/env bash
# Install the cross-built enzimOS desktop compositor (build_desktop_compositor.sh) into the
# phone's chroot at /opt/enz-hyprland. The new tree replaces the old one by rename (a running
# compositor keeps its mapped files); desktop-session.sh uses it when it is there.
set -euo pipefail
cd "$(dirname "$0")/../.."
# (the phone in ENZ_DEVICE; Magisk's su by its path: not every phone has su on the PATH)
. tools/dev/env.sh
B=${ENZ_HYPR_BUILD:-${XDG_CACHE_HOME:-$HOME/.cache}/enzui-mobile-build/hypr}
ST=$B/stage/opt/enz-hyprland
C=/data/local/tmp/chrootarch
[ -x "$ST/bin/enz-hyprland" ] || { echo "build it first: build_desktop_compositor.sh"; exit 1; }
# a tar stream (adb push can't make the library symlinks)
SU "rm -rf $C/opt/enz-hyprland.new; mkdir -p $C/opt/enz-hyprland.new"
tar -C "$ST" -cf - . | A exec-in /debug_ramdisk/su -c "tar -C $C/opt/enz-hyprland.new -xf -"
cat > "$B/install.sh" <<EOF
set -e
rm -rf $C/opt/enz-hyprland.old
chown -R 0:0 $C/opt/enz-hyprland.new
chmod -R a+rX $C/opt/enz-hyprland.new
[ -d $C/opt/enz-hyprland ] && mv $C/opt/enz-hyprland $C/opt/enz-hyprland.old
mv $C/opt/enz-hyprland.new $C/opt/enz-hyprland
rm -rf $C/opt/enz-hyprland.old
EOF
A push "$B/install.sh" /data/local/tmp/enz-hyprland-install.sh >/dev/null
SU "sh /data/local/tmp/enz-hyprland-install.sh; rm /data/local/tmp/enz-hyprland-install.sh"
SU "du -sh $C/opt/enz-hyprland"
