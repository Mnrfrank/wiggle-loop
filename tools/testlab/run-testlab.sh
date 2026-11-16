#!/usr/bin/env bash
# ===== TEST LAB: GAME LOOP =====
# Runs the game's three self-playing scenarios (lib/debug/game_loop.dart) on
# Firebase Test Lab devices and prints each scenario's report.
#   1 tour   — levels 1-2 by real taps, pause, every menu screen
#   2 looks  — a chapter-8 level in Candy, Glass, Clay and Stone
#   3 stress — an 8x8 finale in focus mode, zoomed while the snake runs + daily
#
# Usage:
#   FIREBASE_PROJECT=my-project tools/testlab/run-testlab.sh [app.apk]
# Auth (one of): `gcloud auth login` on your computer, or
#   GCP_SA_KEY_FILE=key.json (a service account with the "Firebase Test Lab
#   Admin" and "Storage Object Viewer" roles on the project).
# Devices: TESTLAB_DEVICES (space-separated gcloud --device specs). The default
# is two free-quota virtual phones (Spark plan: 10 virtual + 5 physical tests a
# day; every scenario on every device counts as one). Real phones add video,
# FPS, CPU and memory graphs, e.g.
#   TESTLAB_DEVICES="model=oriole,version=33"   (a Pixel 6)
# (list them with: gcloud firebase test android models list --filter=form=PHYSICAL)
set -euo pipefail
cd "$(dirname "$0")/../.."
APK="${1:-tools/out/local-release/wiggle-loop-beta.apk}"
PROJECT="${FIREBASE_PROJECT:?set FIREBASE_PROJECT to your Firebase project id}"
DEVICES="${TESTLAB_DEVICES:-model=MediumPhone.arm,version=34 model=SmallPhone.arm,version=33}"
[ -f "$APK" ] || { echo "no APK at $APK (build one: tools/local-release.sh)"; exit 1; }
if [ -n "${GCP_SA_KEY_FILE:-}" ]; then
  gcloud auth activate-service-account --key-file "$GCP_SA_KEY_FILE" --quiet
fi
gcloud config set project "$PROJECT" --quiet >/dev/null

DIR="wiggle-gameloop-$(date +%Y%m%d-%H%M%S)"
ARGS=()
for d in $DEVICES; do ARGS+=(--device "$d"); done
echo "== Test Lab game loop: $APK on: $DEVICES =="
set +e
gcloud firebase test android run \
  --type game-loop --app "$APK" --scenario-numbers 1,2,3 \
  --timeout 12m --results-dir "$DIR" "${ARGS[@]}"
STATUS=$?
set -e

# each scenario's own report (checks, frame times, errors) from the results bucket
BUCKET=$(gcloud storage buckets list --format='value(name)' 2>/dev/null | grep -m1 '^test-lab-' || true)
if [ -n "$BUCKET" ]; then
  OUT="tools/out/testlab/$DIR"; mkdir -p "$OUT"
  gcloud storage cp -r "gs://$BUCKET/$DIR" "tools/out/testlab/" --quiet >/dev/null 2>&1 || true
  echo "== reports (also in $OUT) =="
  find "$OUT" -name 'results_scenario_*.json' -print -exec cat {} \; -exec echo \; 2>/dev/null || true
fi
exit $STATUS
