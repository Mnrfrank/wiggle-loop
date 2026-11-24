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
# K-4: TESTLAB_DEVICES=auto (the CI default) picks from Test Lab's live catalog:
# a virtual phone on each of Android 14, 15 and 16 (API 34/35/36) and the real
# physical phone with the newest Android; TESTLAB_SCENARIOS picks the scenarios
# (CI: 1 = the tour, so a build costs 3 virtual + 1 physical of the free quota).
set -euo pipefail
cd "$(dirname "$0")/../.."
APK="${1:-tools/out/local-release/wiggle-loop-beta.apk}"
PROJECT="${FIREBASE_PROJECT:?set FIREBASE_PROJECT to your Firebase project id}"
DEVICES="${TESTLAB_DEVICES:-model=MediumPhone.arm,version=34 model=SmallPhone.arm,version=33}"
SCENARIOS="${TESTLAB_SCENARIOS:-1,2,3}"
[ -f "$APK" ] || { echo "no APK at $APK (build one: tools/local-release.sh)"; exit 1; }
if [ -n "${GCP_SA_KEY_FILE:-}" ]; then
  gcloud auth activate-service-account --key-file "$GCP_SA_KEY_FILE" --quiet
fi
gcloud config set project "$PROJECT" --quiet >/dev/null

if [ "$DEVICES" = auto ]; then
  gcloud firebase test android models list --format=json > /tmp/testlab-models.json
  DEVICES=$(python3 - <<'PY'
import json
models = json.load(open('/tmp/testlab-models.json'))
virt = [m for m in models if m.get('form') == 'VIRTUAL']
pick = []
pref = ['MediumPhone.arm', 'SmallPhone.arm', 'Pixel2.arm']
for v in ('34', '35', '36'):           # Android 14, 15, 16
    cands = sorted((m for m in virt if v in m.get('supportedVersionIds', [])),
                   key=lambda m: (pref.index(m['id']) if m['id'] in pref else 99, m['id']))
    if cands:
        pick.append(f"model={cands[0]['id']},version={v}")
# the real phone: the newest Android up to 16 (API 36; newer ones are previews)
def top(m):
    vs = [int(x) for x in m.get('supportedVersionIds', []) if x.isdigit() and int(x) <= 36]
    return max(vs) if vs else 0
phys = [m for m in models if m.get('form') == 'PHYSICAL' and top(m)]
if phys:
    best = max(phys, key=lambda m: (top(m), m.get('brand', '').lower() == 'google', m['id']))
    pick.append(f"model={best['id']},version={top(best)}")
print(' '.join(pick))
PY
)
  [ -n "$DEVICES" ] || { echo "no devices found in the Test Lab catalog"; exit 1; }
fi

DIR="wiggle-gameloop-$(date +%Y%m%d-%H%M%S)"
ARGS=()
for d in $DEVICES; do ARGS+=(--device "$d"); done
echo "== Test Lab game loop: $APK on: $DEVICES =="
set +e
gcloud firebase test android run \
  --type game-loop --app "$APK" --scenario-numbers "$SCENARIOS" \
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
