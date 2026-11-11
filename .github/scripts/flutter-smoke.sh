#!/usr/bin/env bash
# Runs inside android-emulator-runner: installs the Flutter APK, launches it,
# taps PLAY, screenshots, and fails on a crash or if the app is not running.
set -uo pipefail
OUT="${1:-smoke}"
mkdir -p "$OUT"
RESULT=0
# wait for the unlocked user (its launcher restart would cover the app) + idle CPU
for i in $(seq 1 120); do
  adb shell dumpsys user 2>/dev/null | grep -q "RUNNING_UNLOCKED" && break
  sleep 2
done
adb shell input keyevent KEYCODE_WAKEUP
adb shell wm dismiss-keyguard 2>/dev/null || true
for i in $(seq 1 30); do
  LOAD=$(adb shell cat /proc/loadavg | cut -d' ' -f1 | tr -d '\r')
  awk -v l="$LOAD" 'BEGIN { exit !(l < 2.5) }' && break
  sleep 4
done
echo "load average before launch: $LOAD"
sleep 15
adb install -r dist/wiggle-loop-flutter.apk || exit 1
adb logcat -c
adb shell am start -W -n com.wiggle.loop/.MainActivity | tee "$OUT/launch.txt"
sleep 10
adb exec-out screencap -p > "$OUT/01-title.png"

# PLAY (home map) sits at design (540, 1660) in a 1080x1920 space fitted to the screen
read -r W H < <(adb shell wm size | grep -o '[0-9]*x[0-9]*' | tail -1 | tr 'x' ' ')
Z=$(awk -v w="$W" -v h="$H" 'BEGIN { z = w / 1080; if (h / 1920 < z) z = h / 1920; print z }')
X=$(awk -v w="$W" -v z="$Z" 'BEGIN { printf "%d", w / 2 }')
Y=$(awk -v h="$H" -v z="$Z" 'BEGIN { printf "%d", h / 2 + (1660 - 960) * z }')
echo "screen ${W}x${H}, tapping PLAY at $X,$Y"
adb shell input tap "$X" "$Y"
sleep 0.6
adb exec-out screencap -p > "$OUT/02-board.png"
sleep 2
# rotate a few board tiles (design board: x 60..1020, y 560..1520) with taps + one hold
for D in "300 800" "540 1040" "780 1280" "540 1040"; do
  set -- $D
  TX=$(awk -v w="$W" -v z="$Z" -v d="$1" 'BEGIN { printf "%d", w / 2 + (d - 540) * z }')
  TY=$(awk -v h="$H" -v z="$Z" -v d="$2" 'BEGIN { printf "%d", h / 2 + (d - 960) * z }')
  adb shell input tap "$TX" "$TY"; sleep 0.4
done
adb shell input swipe "$X" "$(awk -v h="$H" -v z="$Z" 'BEGIN { printf "%d", h / 2 + (1040 - 960) * z }')" "$X" "$(awk -v h="$H" -v z="$Z" 'BEGIN { printf "%d", h / 2 + (1040 - 960) * z }')" 700
sleep 1
adb exec-out screencap -p > "$OUT/03-board-rotated.png"
sleep 3
adb exec-out screencap -p > "$OUT/04-after-3s.png"

PID=$(adb shell pidof com.wiggle.loop | tr -d '\r')
echo "app pid: ${PID:-none}" | tee "$OUT/pid.txt"
[ -n "$PID" ] || { echo "app is not running"; RESULT=1; }

adb logcat -d > "$OUT/logcat.txt"
if grep -E "FATAL EXCEPTION|F/libc|flutter.*(Error|Exception)" "$OUT/logcat.txt" > "$OUT/crashes.txt"; then
  echo "crash / Flutter error found:"; head -20 "$OUT/crashes.txt"; RESULT=1
fi
grep -E "I flutter|Displayed com.wiggle.loop" "$OUT/logcat.txt" | head -20
exit $RESULT
