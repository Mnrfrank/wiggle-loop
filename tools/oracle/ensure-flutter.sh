#!/usr/bin/env bash
# ===== J-2: FLUTTER ON THE ORACLE RUNNER =====
# Called by the CI jobs when they run on the self-hosted Oracle Cloud runner
# (.github/workflows/flutter-app.yml): makes sure the pinned Flutter version
# is the one on PATH (the setup script installed it in /opt/flutter) and puts
# Flutter + the Android SDK on the job's PATH. Usage: ensure-flutter.sh 3.47.9
set -euo pipefail
WANT="${1:?Flutter version}"
FLUTTER_HOME="${FLUTTER_HOME:-/opt/flutter}"
export PATH="$FLUTTER_HOME/bin:$PATH"

if [ ! -x "$FLUTTER_HOME/bin/flutter" ]; then
  echo "::error::Flutter is not installed at $FLUTTER_HOME — run tools/oracle/setup-runner.sh on the server (docs/oracle-runner.md)"
  exit 1
fi
HAVE=$(flutter --version --machine 2>/dev/null | sed -n 's/.*"frameworkVersion": *"\([^"]*\)".*/\1/p' | head -1)
if [ "$HAVE" != "$WANT" ]; then
  echo "Flutter $HAVE on the runner, the project pins $WANT: switching"
  git -C "$FLUTTER_HOME" fetch --depth 1 origin "refs/tags/$WANT:refs/tags/$WANT"
  git -C "$FLUTTER_HOME" checkout -q "$WANT"
  flutter --version
fi
flutter config --no-analytics >/dev/null 2>&1 || true

# the job's later steps see these too
if [ -n "${GITHUB_PATH:-}" ]; then
  echo "$FLUTTER_HOME/bin" >> "$GITHUB_PATH"
  [ -n "${ANDROID_HOME:-}" ] && echo "$ANDROID_HOME/platform-tools" >> "$GITHUB_PATH"
fi
flutter --version | head -1
