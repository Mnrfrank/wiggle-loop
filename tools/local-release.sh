#!/usr/bin/env bash
# ===== LOCAL FALLBACK RELEASE (when GitHub Actions cannot run) =====
# GitHub refuses to start Actions jobs when the account's minutes / spending
# limit run out ("recent account payments have failed or your spending limit
# needs to be increased"). This script does here what CI can still be trusted
# to do on any Linux machine with Flutter, the Android SDK and Playwright:
#   1. flutter analyze + flutter test (all batteries included)
#   2. a real-tap play-through of every screen on the WEB build (headless Chromium)
#   3. a release APK (same app id + test key as CI)
#   4. --publish: uploads it to the BETA release (flutter-apk) with a note that
#      it is a local fallback build, using the gh CLI (needs push rights).
#      Works on the owner's own computer (gh logged in). In a Claude Code cloud
#      session releases and tags cannot be changed (platform rule): there, run
#      without --publish and hand the APK to the owner directly.
# It NEVER touches the stable release or tags: stable still requires the full
# GitHub Actions run (Android emulator play-test + iOS compile), see CLAUDE.md.
# ===== Q-1: SLIDE LAB IS BETA ONLY =====
# Every APK this script writes is a BETA build with Slide Lab switched on
# (--dart-define=LABS=true). No stable candidate is built here (it would cost a
# whole extra build): the stable APK (no LABS) comes only from CI's android job.
#
# Usage: tools/local-release.sh [--publish]
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD
PUBLISH=0; [ "${1:-}" = "--publish" ] && PUBLISH=1
export ANDROID_HOME=${ANDROID_HOME:-/opt/android-sdk}
export PATH="$ANDROID_HOME/platform-tools:/opt/flutter/bin:$PATH"
SHA=$(git rev-parse --short HEAD)
# N-1: the same build number CI gives this commit (tools/build-number.sh)
BUILD=$(bash tools/build-number.sh)
OUT="$ROOT/tools/out/local-release"
mkdir -p "$OUT"

step() { echo; echo "== $* =="; }

step "1/4 analyze + tests ($SHA)"
(cd app && flutter pub get >/dev/null && flutter analyze && flutter test)

step "2/4 web build + real-tap play-through"
(cd app && flutter build web --release --no-web-resources-cdn >/dev/null)
PORT=8799
(cd app/build/web && python3 -m http.server $PORT >/dev/null 2>&1) &
SERVER=$!
trap 'kill $SERVER 2>/dev/null || true' EXIT
sleep 2
PLAYTEST_PORT=$PORT PLAYTEST_SHOTS="$OUT/web-shots" node tools/playtest/web-playtest.mjs | tail -4
# D-2: a short UI monkey on top (random taps, holds, swipes, resizes, screen and
# level jumps); the seed is the build number, so a failure can be replayed
echo "monkey seed $BUILD:"
PLAYTEST_PORT=$PORT node tools/playtest/web-monkey.mjs "${MONKEY_ACTIONS:-300}" "$BUILD" | tail -4

step "3/4 release APK (build $BUILD, beta with Slide Lab)"
# ===== Q-1: SLIDE LAB IS BETA ONLY ===== (both APKs below carry LABS=true)
(cd app && flutter build apk --release --build-number=$BUILD --dart-define=BUILD_NUMBER=$BUILD --dart-define=LABS=true >/dev/null)
APK="$OUT/wiggle-loop-beta.apk"
cp app/build/app/outputs/flutter-apk/app-release.apk "$APK"
cp "$APK" "$OUT/wiggle-loop-flutter.apk"
BT=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)
"$BT/apksigner" verify --print-certs "$APK" | head -2
du -h "$APK"
# E-13: also an arm64-only APK (~half the size: every phone from the last
# years is arm64). Same version code, so it installs over the universal one
# and back; the universal APK stays the published beta.
(cd app && flutter build apk --release --target-platform android-arm64 --build-number=$BUILD --dart-define=BUILD_NUMBER=$BUILD --dart-define=LABS=true >/dev/null)
cp app/build/app/outputs/flutter-apk/app-release.apk "$OUT/wiggle-loop-beta-arm64.apk"
du -h "$OUT/wiggle-loop-beta-arm64.apk"

if [ $PUBLISH = 1 ]; then
  step "4/4 publish to BETA (flutter-apk)"
  NOTES="BETA, LOCAL FALLBACK build $BUILD from commit $SHA. GitHub Actions could not run (account minutes / spending limit), so this was built outside CI after: flutter analyze, every unit test and battery, and a real-tap play-through of every screen on the web build.

NOT run for this build: the Android emulator play-test and the iOS compile. That is why it is beta only; stable still comes only from a fully green GitHub Actions run.

This beta carries Slide Lab, a test mode that is still being tried out. The stable release never has it.

Install: download wiggle-loop-beta.apk on your Android phone and open it."
  # (the flutter-apk tag stays where CI last put it: the notes name this build's commit)
  gh release edit flutter-apk --title "Wiggle Loop 2 — BETA (local build $BUILD, $SHA)" --notes "$NOTES" --prerelease
  gh release upload flutter-apk "$APK" "$OUT/wiggle-loop-flutter.apk" --clobber
  REPO=$(git remote get-url origin | sed -E 's#.*github.com[:/]##; s#\.git$##')
  echo "published: https://github.com/$REPO/releases/download/flutter-apk/wiggle-loop-beta.apk"
else
  step "4/4 skipped publishing (run with --publish to upload to beta)"
fi
