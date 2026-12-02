#!/system/bin/sh
# Runs ON THE PHONE (adb shell sh): repeated App Library / launch / switcher gestures, a soak test.
# Coordinates are for a 1080x2400 screen with the Classic style.
for i in 1 2 3 4 5 6 7 8; do
  input swipe 540 2200 540 900 300; sleep 1.2
  input tap 159 640; sleep 2.5          # suggestion 1
  input swipe 540 2390 540 1400 120; sleep 1.2
  input tap 867 2340; sleep 1.2          # switcher
  input swipe 300 1200 900 1200 250; sleep 1
  input tap 540 2000; sleep 1            # close (tap empty/clear?) 
  input swipe 540 2390 540 1400 120; sleep 1
  input swipe 540 5 540 1400 300; sleep 1.2   # CC
  input swipe 540 2000 540 600 200; sleep 1
  input swipe 900 1300 200 1300 250; sleep 1  # page
  input swipe 200 1300 900 1300 250; sleep 1
done
