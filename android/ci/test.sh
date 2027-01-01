#!/bin/bash
# Plays the whole-day tests on the emulator that is running, then brings back the pictures. Usage: test.sh <width>x<height> <density>
set -u
adb shell wm size "$1"; adb shell wm density "$2"
# The pictures are of 10:07 in New York, so the phone's own clock says so too.
adb shell settings put global sysui_demo_allowed 1
for command in "enter" "clock -e hhmm 1007" "battery -e level 100 -e plugged false" "network -e wifi show -e level 4 -e fully true" "notifications -e visible false"; do
  adb shell am broadcast -a com.android.systemui.demo -e command $command >/dev/null
done
# Emulators are slow to settle, and "System UI isn't responding" would cover the app.
adb shell settings put global hide_error_dialogs 1
adb shell rm -rf /data/local/tmp/shots; adb shell mkdir -p /data/local/tmp/shots
adb install -r app-debug.apk && adb install -r app-debug-androidTest.apk || exit 1
adb logcat -c
# Opened the way a person would, closed with Back, and opened again.
for time in first again; do
  adb shell am start -W -n com.asheesh8.tradejournal/.MainActivity; sleep 3
  adb shell screencap -p /data/local/tmp/shots/00-opened-$time.png
  adb shell dumpsys window windows | grep -E "StatusBar|MainActivity|mSystemUi|sysuiVis|vsysui" | head -20
  adb shell input keyevent BACK; sleep 2
done
adb shell screencap -p /data/local/tmp/shots/00-home.png
timeout 1500 adb shell am instrument -w -r com.asheesh8.tradejournal.test/androidx.test.runner.AndroidJUnitRunner > result.txt
adb logcat -d "AndroidRuntime:E" "*:S" > crash.txt
adb pull /data/local/tmp/shots shots >/dev/null
grep -E "^INSTRUMENTATION_STATUS: (test=|stack=)|STATUS_CODE: -2" result.txt | grep -B2 "CODE: -2"
grep -A25 -E "stack=" result.txt | head -150
head -60 crash.txt
tail -6 result.txt
# "am instrument" says everything is fine even when tests fail.
grep -q "^OK (" result.txt
