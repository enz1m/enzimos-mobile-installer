#!/bin/bash
# setup_wifi_adb.sh <usb serial>: dev phone only. Installs /data/adb/service.d/00-wifi-adb.sh (Magisk
# runs it at every boot: adb also listens on Wi-Fi, port 5555) and turns it on now. The dev tools
# reach the phone at ENZ_DEVICE (<phone address>:5555, see env.sh). Needs Magisk root.
# Never part of the module zip (install.sh refuses a zip with service.d files).
set -euo pipefail
S=${1:?usb serial (adb devices)}
T=$(mktemp)
cat > "$T" <<'EOF'
#!/system/bin/sh
# dev only (tools/dev/setup_wifi_adb.sh): adb on Wi-Fi port 5555 after every boot
(
    until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 2; done
    setprop service.adb.tcp.port 5555
    stop adbd
    start adbd
) &
EOF
adb -s "$S" push "$T" /data/local/tmp/00-wifi-adb.sh >/dev/null 2>&1; rm -f "$T"
adb -s "$S" shell '/debug_ramdisk/su -c "mkdir -p /data/adb/service.d && mv /data/local/tmp/00-wifi-adb.sh /data/adb/service.d/00-wifi-adb.sh && chmod 755 /data/adb/service.d/00-wifi-adb.sh && setprop service.adb.tcp.port 5555 && (stop adbd; start adbd) &"' || true
sleep 4
ip=$(adb -s "$S" shell "ip -4 addr show wlan0" 2>/dev/null | sed -n 's/.*inet \([0-9.]*\).*/\1/p' | head -1)
echo "phone Wi-Fi address: ${ip:-unknown}; adb connect ${ip:-<ip>}:5555"
