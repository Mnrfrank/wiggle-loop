#!/usr/bin/env bash
# ===== K-3: ANDROID 14 ON THE ORACLE SERVER =====
# Oracle's Ampere (ARM) VMs have no KVM, and Google ships no Android emulator
# for ARM Linux, so the emulator play-test can't run there. The kernel has the
# binder driver though, so Android itself runs natively in a container
# (redroid, Android 14 arm64): no emulation, booted in ~15 s. It draws in
# software, whose cost grows with the pixels, so it is a small 540×1200 phone.
# adb sees it at 127.0.0.1:5555 (it also lists it as emulator-5554: set
# ANDROID_SERIAL=127.0.0.1:5555). Usage: redroid.sh start | stop
set -euo pipefail
NAME=wiggle-android
IMAGE="${REDROID_IMAGE:-redroid/redroid:14.0.0-latest}"
case "${1:-start}" in
  start)
    command -v docker >/dev/null || { sudo apt-get update -y && sudo apt-get install -y docker.io; }
    sudo systemctl enable --now docker >/dev/null 2>&1 || true
    sudo modprobe binder_linux devices="binder,hwbinder,vndbinder"
    sudo docker rm -f "$NAME" >/dev/null 2>&1 || true
    # a fresh /data every run, like a newly installed phone
    sudo docker run -d --name "$NAME" --privileged -p 127.0.0.1:5555:5555 "$IMAGE" \
      androidboot.redroid_width=540 androidboot.redroid_height=1200 androidboot.redroid_dpi=210 \
      androidboot.redroid_gpu_mode=guest >/dev/null
    for i in $(seq 1 120); do
      adb connect 127.0.0.1:5555 >/dev/null 2>&1 || true
      if [ "$(adb -s 127.0.0.1:5555 shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; then
        echo "Android booted after $((i * 2)) s: $(adb -s 127.0.0.1:5555 shell getprop ro.build.version.release | tr -d '\r') $(adb -s 127.0.0.1:5555 shell getprop ro.product.cpu.abi | tr -d '\r'), $(adb -s 127.0.0.1:5555 shell wm size | tr -d '\r')"
        exit 0
      fi
      sleep 2
    done
    echo "::error::Android (redroid) did not boot in 4 minutes"; sudo docker logs --tail 40 "$NAME" || true; exit 1
    ;;
  stop)
    adb disconnect 127.0.0.1:5555 >/dev/null 2>&1 || true
    sudo docker rm -f "$NAME" >/dev/null 2>&1 || true
    ;;
esac
