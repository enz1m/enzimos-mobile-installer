#!/bin/bash
# applink_server.sh [stop]: (re)start the App Link server on the phone by hand (dev; the
# Settings switch starts it normally). Log: /data/local/tmp/applink.log
. "$(dirname "$0")/env.sh"
A shell "/debug_ramdisk/su -c 'pkill -f [c]om.example.compositorapp.AppStream'" >/dev/null 2>&1
[ "$1" = stop ] && exit 0
APK=$(A shell pm path com.example.compositorapp | tr -d '\r' | cut -d: -f2)
A shell "/debug_ramdisk/su -c 'CLASSPATH=$APK nohup app_process /system/bin com.example.compositorapp.AppStream > /data/local/tmp/applink.log 2>&1 &'"
sleep 1.5
A shell "/debug_ramdisk/su -c 'cat /data/local/tmp/applink.log'"
