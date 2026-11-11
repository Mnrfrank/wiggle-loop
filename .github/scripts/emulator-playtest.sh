#!/usr/bin/env bash
# Runs inside reactivecircus/android-emulator-runner once the emulator has booted.
# Installs the APK, attaches to the app's WebView debugger, runs playtest.mjs,
# and collects screenshots, a screen recording, logcat and a crash check.
set -uo pipefail
REPORT="${1:-report}"
mkdir -p "$REPORT"
# "boot completed" fires before the user is unlocked; the unlock relaunches the
# launcher on top of whatever is running (that pushed the game to the background
# mid-test once). Wait for the unlocked user + an idle CPU first.
for i in $(seq 1 120); do
  adb shell dumpsys user 2>/dev/null | grep -q "RUNNING_UNLOCKED" && break
  sleep 2
done
echo "user unlocked after ~$((i * 2))s"
adb shell input keyevent KEYCODE_WAKEUP
adb shell wm dismiss-keyguard 2>/dev/null || true
for i in $(seq 1 30); do
  LOAD=$(adb shell cat /proc/loadavg | cut -d' ' -f1 | tr -d '\r')
  awk -v l="$LOAD" 'BEGIN { exit !(l < 2.5) }' && break
  sleep 4
done
echo "load average before launch: $LOAD"
sleep 15
adb install -r dist/wiggle-loop.apk
adb logcat -c
adb shell am start -n com.wiggle.loop/.MainActivity

PID=""
for i in $(seq 1 40); do
  PID=$(adb shell pidof com.wiggle.loop | tr -d '\r')
  [ -n "$PID" ] && break
  sleep 1
done
echo "app pid: ${PID:-none}"
sleep 6

SOCK=""
for i in $(seq 1 30); do
  SOCK=$(adb shell cat /proc/net/unix | grep -o "webview_devtools_remote_[0-9]*" | head -1 | tr -d '\r')
  [ -n "$SOCK" ] && break
  sleep 1
done
echo "devtools socket: ${SOCK:-none}"
adb forward tcp:9222 "localabstract:${SOCK}"

# record the first 3 minutes of play (best effort: not every image has an encoder)
adb shell screenrecord --time-limit 180 --size 540x1170 /sdcard/playtest.mp4 &
REC=$!

node .github/scripts/playtest.mjs "$REPORT"
RESULT=$?

kill $REC 2>/dev/null; sleep 3
adb pull /sdcard/playtest.mp4 "$REPORT/playtest.mp4" 2>/dev/null || true
adb logcat -d > "$REPORT/logcat.txt"
if grep -E "FATAL EXCEPTION|AndroidRuntime: .*Exception" "$REPORT/logcat.txt" > "$REPORT/crashes.txt"; then
  echo "native crash found:"; head -20 "$REPORT/crashes.txt"; RESULT=1
fi
grep -iE "chromium.*(Uncaught|Error)|Capacitor/Console.*Error" "$REPORT/logcat.txt" > "$REPORT/webview-errors.txt" || true
exit $RESULT
