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

# ===== K-2: ANDROID BUILDS ON THE ARM SERVER =====
# Flutter ships its Android AOT compiler (gen_snapshot) for Intel/AMD Linux
# hosts only; on Oracle's Ampere (aarch64) the build looks for a linux-arm64
# copy that doesn't exist. The x86-64 one runs there through qemu (set up by
# setup-runner.sh with the amd64 libraries), so it is fetched for this exact
# engine and put where Flutter looks. Re-fetched when the engine changes.
if [ "$(uname -m)" = "aarch64" ]; then
  # K-3: Ubuntu 20.04's qemu 4.2 crashes running the NDK's x86 clang
  bash "$(dirname "$0")/qemu-modern.sh" || echo "::warning::could not install the modern qemu"
  ENGINE=$(cat "$FLUTTER_HOME/bin/cache/engine.stamp")
  for target in android-arm android-arm64 android-x64; do
    for mode in profile release; do
      dir="$FLUTTER_HOME/bin/cache/artifacts/engine/$target-$mode/linux-arm64"
      if [ "$(cat "$dir/.engine" 2>/dev/null)" != "$ENGINE" ]; then
        echo "gen_snapshot for $target-$mode (engine ${ENGINE:0:10}, x86-64 via qemu)"
        rm -rf "$dir" && mkdir -p "$dir"
        curl -fsSL -o "$dir/gs.zip" "https://storage.googleapis.com/flutter_infra_release/flutter/$ENGINE/$target-$mode/linux-x64.zip"
        unzip -q -o "$dir/gs.zip" -d "$dir" && rm "$dir/gs.zip"
        echo "$ENGINE" > "$dir/.engine"
      fi
    done
  done
  gs="$FLUTTER_HOME/bin/cache/artifacts/engine/android-arm64-release/linux-arm64/gen_snapshot"
  if "$gs" --help >/dev/null 2>&1 || "$gs" --version >/dev/null 2>&1; then
    echo "gen_snapshot (x86-64) runs here through qemu"
  else
    echo "::warning::the x86-64 gen_snapshot does not run on this ARM server (qemu / amd64 libraries missing?): re-run tools/oracle/setup-runner.sh"
  fi
fi

# the job's later steps see these too
if [ -n "${GITHUB_PATH:-}" ]; then
  echo "$FLUTTER_HOME/bin" >> "$GITHUB_PATH"
  [ -n "${ANDROID_HOME:-}" ] && echo "$ANDROID_HOME/platform-tools" >> "$GITHUB_PATH"
fi
flutter --version | head -1
