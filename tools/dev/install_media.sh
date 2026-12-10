#!/bin/bash
# Build and install the hardware video decoders for GStreamer into the chroot's plugin folder:
# GStreamer apps (the browser, Videos) decode H.264 / HEVC / VP9 / VP8 on the phone's video
# hardware. installer/media/gst-msmvidc: Qualcomm's msm_vidc driver (registers nothing where
# /dev/video32 doesn't exist); installer/media/gst-mfc: Samsung's MFC on Google Tensor (registers
# nothing without an s5p-mfc-dec node).
. "$(dirname "$0")/env.sh"
for p in msmvidc mfc; do
  sh "$ROOT/installer/media/gst-$p/build.sh" || exit 1
  A push "$ROOT/installer/media/gst-$p/libgst$p.so" /data/local/tmp/libgst$p.so >/dev/null || exit 1
  A shell '/debug_ramdisk/su -c "
    P=/data/local/tmp/chrootarch/usr/lib/gstreamer-1.0
    mv -f /data/local/tmp/libgst'$p'.so \$P/libgst'$p'.so && chmod 755 \$P/libgst'$p'.so && chown 0:0 \$P/libgst'$p'.so
  "' || exit 1
done
echo "installed the hardware video decoders"
