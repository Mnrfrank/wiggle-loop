#!/usr/bin/env bash
# ===== K-3: A MODERN QEMU FOR THE x86 ANDROID TOOLS =====
# Google ships the NDK's clang, cmake, aapt2 and gen_snapshot for x86-64 Linux
# only; on the ARM Oracle server they run through qemu-user. Ubuntu 20.04's
# qemu (4.2) crashes running the NDK's clang ("qemu: uncaught target signal 11"),
# and 8.2 / 9.2 crash inside Flutter's gen_snapshot. So this installs the
# static qemu-x86_64 from Ubuntu's qemu-user 10.2 (a single self-contained
# binary that runs on 20.04 too; 10.1, 10.2 and 11 all compiled the app in the
# K-3 probe) and points the kernel's x86-64 handler at it. Google's tools are unchanged; only the translator is newer.
# Safe to run again: does nothing once the modern one is in place.
set -euo pipefail
[ "$(uname -m)" = aarch64 ] || exit 0
BIN=/usr/local/bin/qemu-x86_64-modern
HANDLER=/proc/sys/fs/binfmt_misc/qemu-x86_64
MARK=/usr/local/lib/qemu-x86_64-modern.deb
DEB=${QEMU_DEB:-qemu-user_10.2.1+ds-1ubuntu3.3_arm64.deb}
SHA=${QEMU_SHA256:-78cb5cf93e3d603d2bb163e4f43508b6a2f5b64150bb1f22f4226c1b4ebf47d2}
# in place = exactly the pinned, checked package (an older unchecked install is replaced once)
if [ -x "$BIN" ] && grep -qxF "$DEB" "$MARK" 2>/dev/null && grep -q "interpreter $BIN" "$HANDLER" 2>/dev/null; then
  echo "modern qemu in place: $("$BIN" --version | head -1)"; exit 0
fi
# N-1: one pinned package, fetched over HTTPS and checked against its SHA-256
# (copied from Ubuntu's signed index, resolute-updates) before it is unpacked:
# it becomes a root-registered kernel interpreter, so nothing unverified runs.
POOL=https://ports.ubuntu.com/pool/universe/q/qemu/
TMP=$(mktemp -d)
if ! curl -fsSL -o "$TMP/q.deb" "$POOL$DEB"; then
  echo "::warning::$DEB is no longer on $POOL: set QEMU_DEB + QEMU_SHA256 (from Ubuntu's Packages index) to a newer one"; rm -rf "$TMP"; exit 0
fi
echo "$SHA  $TMP/q.deb" | sha256sum -c --quiet - || { echo "::error::$DEB failed its SHA-256 check: not installed"; rm -rf "$TMP"; exit 1; }
dpkg-deb -x "$TMP/q.deb" "$TMP/x"
NEW=$( (ls "$TMP"/x/usr/bin/qemu-x86_64-static "$TMP"/x/usr/bin/qemu-x86_64 2>/dev/null || true) | head -1)
"$NEW" --version >/dev/null 2>&1 || { echo "::warning::$DEB's qemu-x86_64 does not run here"; rm -rf "$TMP"; exit 0; }
sudo install -m 755 "$NEW" "$BIN"
sudo mkdir -p /usr/local/lib && echo "$DEB" | sudo tee "$MARK" >/dev/null
rm -rf "$TMP"
mountpoint -q /proc/sys/fs/binfmt_misc || sudo mount -t binfmt_misc binfmt_misc /proc/sys/fs/binfmt_misc
# switch Ubuntu's old handler off (also for later boots), then register ours
[ -e /usr/share/binfmts/qemu-x86_64 ] && sudo update-binfmts --disable qemu-x86_64 >/dev/null 2>&1 || true
[ -e "$HANDLER" ] && echo -1 | sudo tee "$HANDLER" >/dev/null
# the standard x86-64 ELF magic/mask; F = the kernel keeps the interpreter open
echo ':qemu-x86_64:M::\x7fELF\x02\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\x3e\x00:\xff\xff\xff\xff\xff\xfe\xfe\x00\xff\xff\xff\xff\xff\xff\xff\xff\xfe\xff\xff\xff:'"$BIN"':OCF' \
  | sudo tee /proc/sys/fs/binfmt_misc/register >/dev/null
# keep it after a reboot (binfmt-support re-registers Ubuntu's old one otherwise)
sudo mkdir -p /etc/binfmt.d
echo ':qemu-x86_64:M::\x7fELF\x02\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\x3e\x00:\xff\xff\xff\xff\xff\xfe\xfe\x00\xff\xff\xff\xff\xff\xff\xff\xff\xfe\xff\xff\xff:'"$BIN"':OCF' \
  | sudo tee /etc/binfmt.d/qemu-x86_64-modern.conf >/dev/null
echo "modern qemu installed: $("$BIN" --version | head -1)"
grep -E "interpreter|flags" "$HANDLER"
