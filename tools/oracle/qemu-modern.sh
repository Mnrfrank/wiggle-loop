#!/usr/bin/env bash
# ===== K-3: A MODERN QEMU FOR THE x86 ANDROID TOOLS =====
# Google ships the NDK's clang, cmake, aapt2 and gen_snapshot for x86-64 Linux
# only; on the ARM Oracle server they run through qemu-user. Ubuntu 20.04's
# qemu (4.2) crashes running the NDK's clang ("qemu: uncaught target signal 11"),
# so this installs the static qemu-x86_64 from Ubuntu 24.04 (8.2, a single
# self-contained binary that runs on 20.04 too) and points the kernel's x86-64
# handler at it. Google's tools are unchanged; only the translator is newer.
# Safe to run again: does nothing once the modern one is in place.
set -euo pipefail
[ "$(uname -m)" = aarch64 ] || exit 0
BIN=/usr/local/bin/qemu-x86_64-modern
HANDLER=/proc/sys/fs/binfmt_misc/qemu-x86_64
if [ -x "$BIN" ] && grep -q "interpreter $BIN" "$HANDLER" 2>/dev/null; then
  echo "modern qemu in place: $("$BIN" --version | head -1)"; exit 0
fi
POOL=http://ports.ubuntu.com/pool/universe/q/qemu/
DEB=$(curl -fsSL "$POOL" | grep -o 'qemu-user-static_8\.2\.[^"<>]*_arm64\.deb' | sort -uV | tail -1)
[ -n "$DEB" ] || { echo "::warning::no qemu-user-static 8.2 found on $POOL"; exit 0; }
TMP=$(mktemp -d)
curl -fsSL -o "$TMP/q.deb" "$POOL$DEB"
dpkg-deb -x "$TMP/q.deb" "$TMP/x"
sudo install -m 755 "$TMP/x/usr/bin/qemu-x86_64-static" "$BIN"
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
