#!/usr/bin/env bash
# Runs inside android-emulator-runner: installs the Flutter APK, launches it,
# taps PLAY, screenshots, and fails on a crash or if the app is not running.
set -uo pipefail
OUT="${1:-smoke}"
mkdir -p "$OUT"
RESULT=0
adb install -r dist/wiggle-loop-flutter.apk || exit 1
adb logcat -c
adb shell am start -W -n com.wiggle.loop/.MainActivity | tee "$OUT/launch.txt"
sleep 10
adb exec-out screencap -p > "$OUT/01-title.png"

# PLAY sits at design (540, 1440) in a 1080x1920 space fitted to the screen
read -r W H < <(adb shell wm size | grep -o '[0-9]*x[0-9]*' | tail -1 | tr 'x' ' ')
Z=$(awk -v w="$W" -v h="$H" 'BEGIN { z = w / 1080; if (h / 1920 < z) z = h / 1920; print z }')
X=$(awk -v w="$W" -v z="$Z" 'BEGIN { printf "%d", w / 2 }')
Y=$(awk -v h="$H" -v z="$Z" 'BEGIN { printf "%d", h / 2 + (1440 - 960) * z }')
echo "screen ${W}x${H}, tapping PLAY at $X,$Y"
adb shell input tap "$X" "$Y"
sleep 0.6
adb exec-out screencap -p > "$OUT/02-play-tapped.png"
sleep 5
adb exec-out screencap -p > "$OUT/03-after-5s.png"

PID=$(adb shell pidof com.wiggle.loop | tr -d '\r')
echo "app pid: ${PID:-none}" | tee "$OUT/pid.txt"
[ -n "$PID" ] || { echo "app is not running"; RESULT=1; }

adb logcat -d > "$OUT/logcat.txt"
if grep -E "FATAL EXCEPTION|F/libc|flutter.*(Error|Exception)" "$OUT/logcat.txt" > "$OUT/crashes.txt"; then
  echo "crash / Flutter error found:"; head -20 "$OUT/crashes.txt"; RESULT=1
fi
grep -E "I flutter|Displayed com.wiggle.loop" "$OUT/logcat.txt" | head -20
exit $RESULT
