#!/bin/bash
# Build and install the hardware video decoder for GStreamer (installer/media/gst-msmvidc) into the
# chroot's plugin folder: GStreamer apps (the browser, Videos) decode H.264 / HEVC / VP9 / VP8 on the
# phone's video hardware. Only for the Qualcomm msm_vidc driver (the plugin registers nothing where
# /dev/video32 doesn't exist).
. "$(dirname "$0")/env.sh"
sh "$ROOT/installer/media/gst-msmvidc/build.sh" || exit 1
A push "$ROOT/installer/media/gst-msmvidc/libgstmsmvidc.so" /data/local/tmp/libgstmsmvidc.so >/dev/null || exit 1
A shell '/debug_ramdisk/su -c "
  P=/data/local/tmp/chrootarch/usr/lib/gstreamer-1.0
  mv -f /data/local/tmp/libgstmsmvidc.so \$P/libgstmsmvidc.so && chmod 755 \$P/libgstmsmvidc.so && chown 0:0 \$P/libgstmsmvidc.so
"' || exit 1
echo "installed the hardware video decoder"
