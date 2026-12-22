#!/bin/sh
# Cross-compile a local ARMv7 mainline Linux kernel tree offline for ASUS ZB501KL
# Usage: ./scripts/build-kernel.sh <path-to-linux-src> [output-dir]
set -eu

if [ $# -lt 1 ]; then
	echo "Usage: $0 <path-to-linux-src> [output-dir]"
	echo "Example: $0 ../linux-msm8226 build/local-kernel"
	exit 1
fi

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KSRC="$(cd "$1" && pwd)"
KOUT="${2:-$REPO_ROOT/build/local-kernel}"
mkdir -p "$KOUT"
KOUT="$(cd "$KOUT" && pwd)"

JOBS="${JOBS:-$(nproc)}"
CROSS="${CROSS_COMPILE:-arm-linux-gnueabihf-}"

echo "=== Cross-compiling ARMv7 kernel from $KSRC (CROSS_COMPILE=$CROSS, -j$JOBS) ==="
make -C "$KSRC" ARCH=arm CROSS_COMPILE="$CROSS" -j"$JOBS" zImage modules
rm -rf "$KOUT/boot" "$KOUT/lib"
mkdir -p "$KOUT/boot"
cp -f "$KSRC/arch/arm/boot/zImage" "$KOUT/boot/vmlinuz"
make -C "$KSRC" ARCH=arm CROSS_COMPILE="$CROSS" INSTALL_MOD_PATH="$KOUT" INSTALL_MOD_STRIP=1 modules_install

echo "OK: Local kernel ready at $KOUT"
echo "Build image offline with:"
echo "  ./scripts/build-all.sh --profile dev --offline --kernel-dir $KOUT"
