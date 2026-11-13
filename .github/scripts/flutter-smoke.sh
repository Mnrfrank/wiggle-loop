#!/usr/bin/env bash
# Runs inside android-emulator-runner: installs the Flutter APK, plays a real
# session with flutter-playtest.mjs, records the screen, and fails on a failed
# check, a crash, or if the app is not running.
set -uo pipefail
OUT="${1:-smoke}"
mkdir -p "$OUT"
RESULT=0
# wait for the unlocked user (its launcher restart would cover the app) + idle CPU
for i in $(seq 1 120); do
  adb shell dumpsys user 2>/dev/null | grep -q "RUNNING_UNLOCKED" && break
  sleep 2
done
# a busy, freshly booted emulator often shows "Pixel Launcher isn't responding"
# over everything; those dialogs are the emulator's, never the game's: hide them
adb shell settings put global hide_error_dialogs 1 || true
adb shell input keyevent KEYCODE_WAKEUP
adb shell wm dismiss-keyguard 2>/dev/null || true
for i in $(seq 1 30); do
  LOAD=$(adb shell cat /proc/loadavg | cut -d' ' -f1 | tr -d '\r')
  awk -v l="$LOAD" 'BEGIN { exit !(l < 2.5) }' && break
  sleep 4
done
echo "load average before launch: $LOAD"
sleep 15
adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS >/dev/null 2>&1 || true
adb install -r dist/wiggle-loop-flutter.apk || exit 1
adb logcat -c
adb shell screenrecord --time-limit 170 --size 540x1200 /sdcard/playtest.mp4 &
REC=$!
adb shell am start -W -n com.wiggle.loop/.MainActivity | tee "$OUT/launch.txt"

# the driven session: home -> PLAY -> level 1 by real taps -> escape (3 stars)
# -> NEXT -> background/resume -> cold restart keeps the save
node .github/scripts/flutter-playtest.mjs "$OUT" || RESULT=1

kill $REC 2>/dev/null; sleep 3
adb pull /sdcard/playtest.mp4 "$OUT/playtest.mp4" 2>/dev/null || true
PID=$(adb shell pidof com.wiggle.loop | tr -d '\r')
echo "app pid: ${PID:-none}" | tee "$OUT/pid.txt"
[ -n "$PID" ] || { echo "app is not running"; RESULT=1; }

adb logcat -d > "$OUT/logcat.txt"
if cat "$OUT"/logcat*.txt | grep -E "FATAL EXCEPTION|F/libc|E/flutter" > "$OUT/crashes.txt"; then
  echo "crash / Flutter error found:"; head -20 "$OUT/crashes.txt"; RESULT=1
fi
grep -E "I flutter|Displayed com.wiggle.loop" "$OUT/logcat.txt" | head -20
exit $RESULT
