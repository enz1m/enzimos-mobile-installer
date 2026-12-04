#!/bin/bash
# install_wpe.sh [build/wpe/wpe-aarch64.tar.zst]: install the aarch64 WPE WebKit engine (tools/wpe-cross)
#  - into the phone's chroot /usr/local (runtime only: libraries, the WPE processes, inspector data)
#  - into the cross sysroot ($SCRATCH/aarch64-sysroot): headers, pkg-config files and libraries, so
#    build_enzui_app.sh can build the browser (wpe-webkit-2.0, wpe-platform-2.0, wpe-1.0)
. "$(dirname "$0")/env.sh"
TAR=$(realpath "${1:-$ROOT/build/wpe/wpe-aarch64.tar.zst}")
SYS=$SCRATCH/aarch64-sysroot
W=$(mktemp -d -p "$SCRATCH") && trap 'rm -rf "$W"' EXIT
tar -I zstd -xf "$TAR" -C "$W"
L=$W/usr/local
# cross sysroot (the .pc files keep prefix /usr/local; libwpe's say /usr)
mkdir -p "$SYS/usr/local/lib" "$SYS/usr/lib/pkgconfig"
cp -a "$L/include" "$SYS/usr/local/"
cp -a "$L/include/wpe-1.0" "$SYS/usr/include/"
cp -a "$L"/lib/*.so* "$SYS/usr/local/lib/"
cp -a "$L"/lib/libwpe-1.0.so* "$SYS/usr/lib/"
cp "$L"/lib/pkgconfig/*.pc "$SYS/usr/lib/pkgconfig/"
echo "sysroot: $(PKG_CONFIG_SYSROOT_DIR=$SYS PKG_CONFIG_LIBDIR=$SYS/usr/lib/pkgconfig pkg-config --modversion wpe-webkit-2.0)"
# phone: runtime only (Android's toybox tar cannot read GNU tar: the chroot's tar extracts)
rm -rf "$L/include" "$L/lib/pkgconfig" "$L"/lib/*.a
(cd "$W" && tar -cf rt.tar usr)
A push "$W/rt.tar" /data/local/tmp/wpe-rt.tar >/dev/null || exit 1
A shell "/debug_ramdisk/su -c '
  C=/data/local/tmp/chrootarch
  pkill -x enzim-browser; pkill -x WPEWebProcess; pkill -x WPENetworkProcess; pkill -x WPEGPUProcess; sleep 1
  mkdir -p \$C/root/.cache && mv -f /data/local/tmp/wpe-rt.tar \$C/root/.cache/wpe-rt.tar
  chroot \$C /usr/bin/tar --no-same-owner -xf /root/.cache/wpe-rt.tar -C / && rm \$C/root/.cache/wpe-rt.tar
  [ -f \$C/etc/ld.so.conf.d/usr-local.conf ] || echo /usr/local/lib > \$C/etc/ld.so.conf.d/usr-local.conf
  chroot \$C /usr/bin/ldconfig
  chroot \$C /usr/bin/ldd /usr/local/lib/libWPEWebKit-2.0.so.1 | grep \"not found\" || echo phone: engine libraries resolve'"
