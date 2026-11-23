#!/usr/bin/env bash
# ===== J-2: ORACLE CLOUD BUILD SERVER =====
# Turns a fresh Oracle Cloud Ubuntu VM into a self-hosted GitHub Actions
# runner for this repository, so CI runs there and uses NO GitHub minutes.
# Read docs/oracle-runner.md first; this is its step 5.
#
#   RUNNER_TOKEN=<token from GitHub> bash setup-runner.sh [--with-playtest]
#
# RUNNER_TOKEN: GitHub → the repo → Settings → Actions → Runners → New
#   self-hosted runner → the token in the "Configure" box (valid ~1 hour,
#   used once, never stored by this script).
# REPO_URL (optional): defaults to this repository's GitHub URL.
# --with-playtest: also installs Node + Chromium so tools/local-release.sh
#   (the full local gate: web play-through + UI monkey) runs here too.
#
# Works on x86_64 and on Oracle's Always Free Ampere (aarch64), Ubuntu 20.04,
# 22.04 or 24.04. Safe to run
# again: every step skips what is already in place.
set -euo pipefail

FLUTTER_VERSION="${FLUTTER_VERSION:-3.47.9}"      # keep in step with .github/workflows/flutter-app.yml
REPO_URL="${REPO_URL:-https://github.com/Mnrfrank/wiggle-loop}"
RUNNER_DIR="${RUNNER_DIR:-$HOME/actions-runner}"
FLUTTER_HOME=/opt/flutter
ANDROID_HOME=/opt/android-sdk
WITH_PLAYTEST=0
for a in "$@"; do [ "$a" = "--with-playtest" ] && WITH_PLAYTEST=1; done

ARCH=$(uname -m)
say() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
[ "$(id -u)" -eq 0 ] && { echo "Run this as the normal user (ubuntu), not root: it uses sudo where needed."; exit 1; }

# ---- 1. system packages ---------------------------------------------------------
say "1/7 System packages"
sudo apt-get update -y
sudo apt-get install -y git curl unzip xz-utils zip jq ca-certificates openjdk-17-jdk-headless \
  libglu1-mesa clang cmake ninja-build pkg-config
if ! command -v gh >/dev/null; then
  # the GitHub CLI: the 'promote' job publishes releases with it
  sudo mkdir -p -m 755 /etc/apt/keyrings
  curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo tee /etc/apt/keyrings/githubcli-archive-keyring.gpg >/dev/null
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
    | sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null
  sudo apt-get update -y && sudo apt-get install -y gh
fi

# ---- 2. swap: Gradle + the Dart analyzer like memory --------------------------------
say "2/7 Swap"
MEM_GB=$(awk '/MemTotal/ {printf "%d", $2/1024/1024}' /proc/meminfo)
if [ "$MEM_GB" -lt 12 ] && ! swapon --show | grep -q /swapfile; then
  sudo fallocate -l 8G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile && sudo swapon /swapfile
  echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab >/dev/null
  echo "added 8 GB of swap (the VM has ${MEM_GB} GB of memory)"
else
  echo "memory ${MEM_GB} GB — swap not needed or already on"
fi

# ---- 3. Flutter (pinned) ------------------------------------------------------------
say "3/7 Flutter $FLUTTER_VERSION in $FLUTTER_HOME"
if [ ! -x "$FLUTTER_HOME/bin/flutter" ]; then
  sudo mkdir -p "$FLUTTER_HOME" && sudo chown "$USER" "$FLUTTER_HOME"
  git clone --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$FLUTTER_HOME"
fi
export PATH="$FLUTTER_HOME/bin:$PATH"
flutter config --no-analytics >/dev/null
flutter --version | head -1

# ---- 4. Android SDK -----------------------------------------------------------------
say "4/7 Android SDK in $ANDROID_HOME"
if [ ! -d "$ANDROID_HOME/cmdline-tools/latest" ]; then
  sudo mkdir -p "$ANDROID_HOME" && sudo chown "$USER" "$ANDROID_HOME"
  TOOLS=commandlinetools-linux-13114758_latest.zip
  curl -fsSL -o /tmp/$TOOLS "https://dl.google.com/android/repository/$TOOLS"
  unzip -q -o /tmp/$TOOLS -d "$ANDROID_HOME/cmdline-tools" && mv "$ANDROID_HOME/cmdline-tools/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest"
fi
export ANDROID_HOME ANDROID_SDK_ROOT="$ANDROID_HOME" PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"
yes | sdkmanager --licenses >/dev/null || true
sdkmanager "platform-tools" "platforms;android-36" "build-tools;36.0.0" >/dev/null
flutter config --android-sdk "$ANDROID_HOME" >/dev/null
if [ "$ARCH" = "aarch64" ]; then
  # Google ships the Android build tools (aapt2, zipalign…) for x86_64 only.
  # qemu runs them on the Ampere CPU; step 7 of the guide checks it works.
  say "   aarch64: x86_64 helpers for the Android build tools"
  sudo apt-get install -y qemu-user-static binfmt-support
  if ! dpkg --print-foreign-architectures | grep -q amd64; then
    sudo dpkg --add-architecture amd64
    # the arm64 mirrors (ports.ubuntu.com) don't carry amd64 packages: keep
    # them for arm64 and add the main archive for amd64 only. Ubuntu 24.04
    # lists its mirrors in ubuntu.sources (deb822), 20.04/22.04 in sources.list.
    CODENAME=$(. /etc/os-release && echo "$VERSION_CODENAME")
    if [ -f /etc/apt/sources.list.d/ubuntu.sources ]; then
      grep -q '^Architectures:' /etc/apt/sources.list.d/ubuntu.sources ||
        sudo sed -i '/^Types:/a Architectures: arm64' /etc/apt/sources.list.d/ubuntu.sources
      printf 'Types: deb\nURIs: http://archive.ubuntu.com/ubuntu/\nSuites: %s %s-updates %s-security\nComponents: main universe\nArchitectures: amd64\nSigned-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg\n' \
        "$CODENAME" "$CODENAME" "$CODENAME" | sudo tee /etc/apt/sources.list.d/ubuntu-amd64.sources >/dev/null
    else
      # one-line format: "deb http://…ports.ubuntu.com/…" → "deb [arch=arm64] http://…"
      sudo sed -i -E 's#^deb (https?://[^ ]*ports\.ubuntu\.com)#deb [arch=arm64] \1#' /etc/apt/sources.list
      for f in /etc/apt/sources.list.d/*.list; do
        [ -e "$f" ] && sudo sed -i -E 's#^deb (https?://[^ ]*ports\.ubuntu\.com)#deb [arch=arm64] \1#' "$f"
      done
      printf 'deb [arch=amd64] http://archive.ubuntu.com/ubuntu %s main universe\ndeb [arch=amd64] http://archive.ubuntu.com/ubuntu %s-updates main universe\ndeb [arch=amd64] http://security.ubuntu.com/ubuntu %s-security main universe\n' \
        "$CODENAME" "$CODENAME" "$CODENAME" | sudo tee /etc/apt/sources.list.d/ubuntu-amd64.list >/dev/null
    fi
    sudo apt-get update -y
  fi
  sudo apt-get install -y libc6:amd64 libstdc++6:amd64 zlib1g:amd64
fi
flutter precache --android >/dev/null
yes | flutter doctor --android-licenses >/dev/null 2>&1 || true

# ---- 5. (optional) Node + Chromium for the local gate --------------------------------
if [ "$WITH_PLAYTEST" = 1 ]; then
  say "5/7 Node + Chromium (web play-through + UI monkey)"
  if ! command -v node >/dev/null; then
    curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash -
    sudo apt-get install -y nodejs
  fi
  sudo npx -y playwright@1.49.1 install-deps chromium
  npx -y playwright@1.49.1 install chromium
else
  say "5/7 Node + Chromium skipped (add --with-playtest for tools/local-release.sh)"
fi

# ---- 6. the GitHub Actions runner -------------------------------------------------------
say "6/7 GitHub Actions runner in $RUNNER_DIR"
if [ ! -f "$RUNNER_DIR/.runner" ]; then
  : "${RUNNER_TOKEN:?Set RUNNER_TOKEN (GitHub → Settings → Actions → Runners → New self-hosted runner)}"
  case "$ARCH" in aarch64) RARCH=arm64 ;; x86_64) RARCH=x64 ;; *) echo "unsupported CPU $ARCH"; exit 1 ;; esac
  VER=$(curl -fsSL https://api.github.com/repos/actions/runner/releases/latest | jq -r .tag_name | sed 's/^v//')
  mkdir -p "$RUNNER_DIR" && cd "$RUNNER_DIR"
  curl -fsSL -o runner.tgz "https://github.com/actions/runner/releases/download/v$VER/actions-runner-linux-$RARCH-$VER.tar.gz"
  tar xzf runner.tgz && rm runner.tgz
  ./config.sh --unattended --url "$REPO_URL" --token "$RUNNER_TOKEN" \
    --name "oracle-$(hostname)" --labels oracle --work _work --replace
fi
cd "$RUNNER_DIR"
# what every job sees (Flutter, the Android SDK, Java)
cat > .env <<EOF
ANDROID_HOME=$ANDROID_HOME
ANDROID_SDK_ROOT=$ANDROID_HOME
JAVA_HOME=$(dirname "$(dirname "$(readlink -f "$(command -v javac)")")")
FLUTTER_HOME=$FLUTTER_HOME
PATH=$FLUTTER_HOME/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:/usr/local/bin:/usr/bin:/bin
EOF
sudo ./svc.sh install "$USER" >/dev/null 2>&1 || true
sudo ./svc.sh start || true
sudo ./svc.sh status | head -5 || true

# ---- 7. self-check ----------------------------------------------------------------------
say "7/7 Self-check"
echo "CPU: $ARCH · memory: ${MEM_GB} GB · disk free: $(df -h "$HOME" | awk 'NR==2 {print $4}')"
flutter --version | head -1
java -version 2>&1 | head -1
echo
echo "Done. In GitHub → Settings → Actions → Runners the runner 'oracle-$(hostname)' should show Idle."
echo "Next: docs/oracle-runner.md, step 6 (turn it on with the ORACLE_TESTS variable) and step 7 (Android builds)."
