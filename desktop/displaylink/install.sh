#!/bin/bash
# Desktop mode on a DisplayLink dock: put DisplayLink's userspace driver into the phone's chroot,
# with our libevdi stand-in (evdi_shim.c) and a libusb built without udev (the chroot has no udevd,
# and the udev build of libusb finds no devices there). See desktop/displaylink/README.md.
#
#   desktop/displaylink/install.sh          download (if needed), build, install on the phone
set -euo pipefail
cd "$(dirname "$0")/../.."
. tools/dev/env.sh

W=~/.cache/enzui-mobile-build/displaylink-dl
B=~/.cache/enzui-mobile-build/displaylink-build
CC=~/.cache/enzui-mobile-build/aarch64-cc.sh
ROOT=/data/local/tmp/chrootarch
mkdir -p "$W" "$B"

# 1. DisplayLink USB Graphics Software for Ubuntu 6.4 (DisplayLink's EULA applies; local use)
URL="https://www.synaptics.com/sites/default/files/exe_files/2026-10/DisplayLink%20USB%20Graphics%20Software%20for%20Ubuntu6.4-EXE.zip"
SUM=7e1a81d2194a40b20de704cb3846d66cbfb1e7837e30de23455729ba14f0296d
if [ ! -f "$W/ex/aarch64-linux-gnu/DisplayLinkManager" ]; then
    [ -f "$W/dl.zip" ] || curl -sSL -o "$W/dl.zip" "$URL"
    echo "$SUM  $W/dl.zip" | sha256sum -c
    rm -rf "$W/zip" "$W/ex" && mkdir -p "$W/zip" "$W/ex"
    unzip -q "$W/dl.zip" -d "$W/zip"
    RUN=$(find "$W/zip" -name '*.run' | head -1)
    # a makeself archive: the gzip'd tar after the script header
    SKIP=$(awk '/^__ARCHIVE_BELOW__|^eval \$finish; exit \$res/{print NR+1; exit}' "$RUN")
    if [ -n "$SKIP" ]; then
        tail -n +"$SKIP" "$RUN" > "$W/payload.bin"
    else
        sh "$RUN" --noexec --keep --target "$W/ex"
    fi
    [ -f "$W/payload.bin" ] && gzip -dc "$W/payload.bin" | tar -x -C "$W/ex"
fi

# 2. libusb 1.0.27 without udev (reads sysfs / netlink itself)
LU=$W/libusb/libusb-1.0.27
if [ ! -f "$LU/libusb/.libs/libusb-1.0.so.0.4.0" ]; then
    mkdir -p "$W/libusb"
    curl -sSLo "$W/libusb/libusb.tar.bz2" https://github.com/libusb/libusb/releases/download/v1.0.27/libusb-1.0.27.tar.bz2
    echo "ffaa41d741a8a3bee244ac8e54a72ea05bf2879663c098c82fc5757853441575  $W/libusb/libusb.tar.bz2" | sha256sum -c
    tar xjf "$W/libusb/libusb.tar.bz2" -C "$W/libusb"
    (cd "$LU" && CC=$CC ./configure --host=aarch64-linux-gnu --disable-udev --disable-static --enable-shared >/dev/null && make -j8 >/dev/null)
fi

# 3. the libevdi stand-in
"$CC" -shared -fPIC -O2 -Wall -Wl,-soname,libevdi.so.1 -o "$B/libevdi.so.1" desktop/displaylink/evdi_shim.c -lpthread

# 4. onto the phone: /opt/displaylink in the chroot (the compositor starts it when a dock is plugged in)
T=/data/local/tmp/dl-stage
A shell "rm -rf $T; mkdir -p $T"
adb push "$W/ex/aarch64-linux-gnu/DisplayLinkManager" $W/ex/*.spkg "$B/libevdi.so.1" "$T/" >/dev/null
adb push "$LU/libusb/.libs/libusb-1.0.so.0.4.0" "$T/libusb-1.0.so.0" >/dev/null
SU "pidof DisplayLinkManager >/dev/null && kill \$(pidof DisplayLinkManager); \
    mkdir -p $ROOT/opt/displaylink $ROOT/var/log/displaylink && \
    for f in $T/*; do cp \$f $ROOT/opt/displaylink/.new && mv $ROOT/opt/displaylink/.new $ROOT/opt/displaylink/\${f##*/}; done && \
    chown -R 0:0 $ROOT/opt/displaylink && chmod 755 $ROOT/opt/displaylink/DisplayLinkManager $ROOT/opt/displaylink/*.so* && \
    rm -rf $T && ls $ROOT/opt/displaylink"
echo "installed: the compositor starts DisplayLinkManager when the dock is plugged in"
