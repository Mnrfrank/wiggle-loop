#!/usr/bin/env bash
# ===== N-1: ONE BUILD NUMBER FOR EVERY BUILD =====
# Android installs an APK over another only if its versionCode is higher. CI
# used 1000 + run number and the local fallback (tools/local-release.sh)
# 50000 + commit count, so ONE local build blocked every later CI build
# (INSTALL_FAILED_VERSION_DOWNGRADE) until the game was uninstalled, progress
# and all. Now both use the same clock: 100000 + minutes from 2026-11-01 to the
# commit's own time. A newer commit always gets a higher number (wherever it
# is built), every job of a run agrees, and it stays above every number used
# before (v1 web, 1000+N, 50000+N) and far below Android's limit (2.1e9).
set -euo pipefail
T=$(git -C "$(dirname "$0")/.." log -1 --format=%ct HEAD)
echo $(( 100000 + (T - 1793491200) / 60 ))
