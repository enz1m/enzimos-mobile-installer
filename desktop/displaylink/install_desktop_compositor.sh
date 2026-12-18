#!/usr/bin/env bash
# Install the cross-built enzimOS desktop compositor (build_desktop_compositor.sh) into the
# phone's chroot at /opt/enzimos-hyprland. The new tree replaces the old one by rename (a running
# compositor keeps its mapped files); desktop-session.sh uses it when it is there.
set -euo pipefail
cd "$(dirname "$0")/../.."
# (the phone in ENZ_DEVICE; Magisk's su by its path: not every phone has su on the PATH)
. tools/dev/env.sh
B=${ENZ_HYPR_BUILD:-${XDG_CACHE_HOME:-$HOME/.cache}/enzui-mobile-build/hypr}
ST=$B/stage/opt/enzimos-hyprland
C=/data/local/tmp/chrootarch
[ -x "$ST/bin/enzimos-hyprland" ] || { echo "build it first: build_desktop_compositor.sh"; exit 1; }
# a tar stream (adb push can't make the library symlinks)
SU "rm -rf $C/opt/enzimos-hyprland.new; mkdir -p $C/opt/enzimos-hyprland.new"
tar -C "$ST" -cf - . | A exec-in /debug_ramdisk/su -c "tar -C $C/opt/enzimos-hyprland.new -xf -"
cat > "$B/install.sh" <<EOF
set -e
rm -rf $C/opt/enzimos-hyprland.old
chown -R 0:0 $C/opt/enzimos-hyprland.new
chmod -R a+rX $C/opt/enzimos-hyprland.new
[ -d $C/opt/enzimos-hyprland ] && mv $C/opt/enzimos-hyprland $C/opt/enzimos-hyprland.old
mv $C/opt/enzimos-hyprland.new $C/opt/enzimos-hyprland
rm -rf $C/opt/enzimos-hyprland.old
# (the tree from before the compositor took its enzimos- name)
rm -rf $C/opt/enz-hyprland
EOF
A push "$B/install.sh" /data/local/tmp/enzimos-hyprland-install.sh >/dev/null
SU "sh /data/local/tmp/enzimos-hyprland-install.sh; rm /data/local/tmp/enzimos-hyprland-install.sh"
SU "du -sh $C/opt/enzimos-hyprland"
