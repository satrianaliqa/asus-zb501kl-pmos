#!/bin/sh
# Build a Smart TWRP Flashable ZIP for ASUS ZenFone Live (ZB501KL / ASUS_A007)
# Usage: scripts/build-twrp-zip.sh <profile> <out-dir> <kernel-version> <debug-mode>
set -eu

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROFILE="${1:-prod}"
OUT_DIR="${2:-$REPO_ROOT/out}"
KVER="${3:-unknown}"
DEBUG_MODE="${4:-0}"

OUT_DIR="$(cd "$OUT_DIR" && pwd)"
BOOT_IMG="$OUT_DIR/boot-zb501kl-${PROFILE}.img"
ROOTFS_TGZ="$OUT_DIR/zb501kl-rootfs-${PROFILE}.tar.gz"
ZIP_OUT="$OUT_DIR/zb501kl-pmos-${PROFILE}.zip"

[ -s "$BOOT_IMG" ] || { echo "ERROR: Missing $BOOT_IMG" >&2; exit 1; }
[ -s "$ROOTFS_TGZ" ] || { echo "ERROR: Missing $ROOTFS_TGZ" >&2; exit 1; }

GIT_SHA="$(git -C "$REPO_ROOT" rev-parse --short HEAD 2>/dev/null || echo 'unknown')"
STAGE="$REPO_ROOT/build/twrp-zip-${PROFILE}"
rm -rf "$STAGE"
mkdir -p "$STAGE/META-INF/com/google/android"

cp -f "$REPO_ROOT/twrp/update-binary" "$STAGE/META-INF/com/google/android/update-binary"
chmod 755 "$STAGE/META-INF/com/google/android/update-binary"
echo "# Dummy updater-script (real logic is in POSIX sh update-binary)" > "$STAGE/META-INF/com/google/android/updater-script"

cp -f "$BOOT_IMG" "$STAGE/boot.img"
cp -f "$ROOTFS_TGZ" "$STAGE/rootfs.tar.gz"

cat > "$STAGE/metadata.env" <<EOF
BUILD_PROFILE="$PROFILE"
DEBUG_MODE="$DEBUG_MODE"
KERNEL_VERSION="$KVER"
GIT_SHA="$GIT_SHA"
EOF

(cd "$STAGE" && sha256sum boot.img rootfs.tar.gz metadata.env > SHA256SUMS.txt)

rm -f "$ZIP_OUT"
python3 - "$STAGE" "$ZIP_OUT" <<'PY'
import os, sys, zipfile

stage, out_zip = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out_zip, "w", compression=zipfile.ZIP_STORED) as zf:
    for root, dirs, files in os.walk(stage):
        dirs.sort()
        for name in sorted(files):
            full = os.path.join(root, name)
            arc = os.path.relpath(full, stage)
            zi = zipfile.ZipInfo(arc)
            zi.date_time = (2026, 1, 1, 0, 0, 0)
            zi.external_attr = (0o100755 if name == "update-binary" else 0o100644) << 16
            with open(full, "rb") as f:
                zf.writestr(zi, f.read(), compress_type=zipfile.ZIP_STORED)
PY

rm -rf "$STAGE"
echo "Built Smart TWRP ZIP: $ZIP_OUT ($(wc -c < "$ZIP_OUT") bytes)"
