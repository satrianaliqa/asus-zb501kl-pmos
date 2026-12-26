#!/bin/sh
set -eu

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROFILE="prod"
EXTRA_CMDLINE=""
OUT_DIR="$REPO_ROOT/out"
CACHE_DIR="$REPO_ROOT/build/cache"
KERNEL_APK_OVERRIDE=""
KERNEL_DIR_OVERRIDE=""
OFFLINE=0
BUILD_ROOTFS=1
REFRESH_INDEX=0
MAX_BOOT_BYTES=$((32 * 1024 * 1024))

need_arg() {
	if [ "$#" -lt 2 ] || [ -z "$2" ]; then
		echo "ERROR: option $1 requires a value" >&2
		exit 1
	fi
}

while [ $# -gt 0 ]; do
	case "$1" in
		--profile) need_arg "$@"; PROFILE="$2"; shift 2 ;;
		--extra-cmdline) need_arg "$@"; EXTRA_CMDLINE="$2"; shift 2 ;;
		--out-dir) need_arg "$@"; OUT_DIR="$2"; shift 2 ;;
		--cache-dir) need_arg "$@"; CACHE_DIR="$2"; shift 2 ;;
		--kernel-apk) need_arg "$@"; KERNEL_APK_OVERRIDE="$2"; shift 2 ;;
		--kernel-dir) need_arg "$@"; KERNEL_DIR_OVERRIDE="$2"; shift 2 ;;
		--offline) OFFLINE=1; shift ;;
		--no-rootfs) BUILD_ROOTFS=0; shift ;;
		--refresh-index) REFRESH_INDEX=1; shift ;;
		*) echo "Unknown arg: $1" >&2; exit 1 ;;
	esac
done

case "$PROFILE" in
	prod) PROFILE_FILE="$REPO_ROOT/config/profile.main.env" ;;
	dev)  PROFILE_FILE="$REPO_ROOT/config/profile.dev.env" ;;
	*) echo "Invalid profile '$PROFILE' (use prod or dev)" >&2; exit 1 ;;
esac

. "$PROFILE_FILE"
FULL_CMDLINE="$KERNEL_CMDLINE${EXTRA_CMDLINE:+ $EXTRA_CMDLINE}"

mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"
WORK="$REPO_ROOT/build/work-$PROFILE"
CACHE="$CACHE_DIR"
rm -rf "$WORK"
mkdir -p "$WORK/kernel" "$WORK/initramfs" "$WORK/rootfs"

echo "=== Building ASUS ZB501KL (profile=$BUILD_PROFILE, debug=$DEBUG_MODE, offline=$OFFLINE) ==="

# 1. Build DTB
"$REPO_ROOT/scripts/build-dtb.sh" "$OUT_DIR"

# 2. Fetch or use offline cached Alpine minirootfs & userspace APKs (kernel is built from source!)
if [ "$OFFLINE" = "1" ]; then
	echo "Offline mode: using local cache at $CACHE (zero network calls)"
	if [ -s "$CACHE/minirootfs-path.txt" ] && [ -f "$(cat "$CACHE/minirootfs-path.txt")" ]; then
		MINIROOTFS="$(cat "$CACHE/minirootfs-path.txt")"
	else
		MINIROOTFS="$(ls -t "$CACHE"/alpine-minirootfs-*-armv7.tar.gz 2>/dev/null | head -n 1 || true)"
	fi
	if [ -z "$MINIROOTFS" ]; then
		echo "ERROR: No alpine-minirootfs-*-armv7.tar.gz found in $CACHE" >&2
		exit 1
	fi
	APK_LIST="$CACHE/apks-manifest.txt"
	INITRAMFS_APK_LIST="$CACHE/initramfs-apks-manifest.txt"
	if [ ! -s "$APK_LIST" ]; then
		APK_LIST="$WORK/apks-manifest.txt"
		ls "$CACHE"/apks/*.apk > "$APK_LIST" 2>/dev/null || true
	fi
	if [ ! -s "$APK_LIST" ]; then
		echo "ERROR: No cached .apk files found in $CACHE/apks/" >&2
		exit 1
	fi
	if [ ! -s "$INITRAMFS_APK_LIST" ]; then
		INITRAMFS_APK_LIST="$APK_LIST"
	fi
else
	if [ "$REFRESH_INDEX" = "1" ]; then
		python3 "$REPO_ROOT/scripts/fetch-packages.py" --cache-dir "$CACHE" --refresh-index
	else
		python3 "$REPO_ROOT/scripts/fetch-packages.py" --cache-dir "$CACHE"
	fi
	MINIROOTFS="$(cat "$CACHE/minirootfs-path.txt")"
	APK_LIST="$CACHE/apks-manifest.txt"
	INITRAMFS_APK_LIST="$CACHE/initramfs-apks-manifest.txt"
fi

# 3. Prepare kernel binary + modules (default: build from source in kernel/linux!)
if [ -n "$KERNEL_APK_OVERRIDE" ]; then
	echo "Using local kernel APK override: $KERNEL_APK_OVERRIDE"
	tar -xzf "$KERNEL_APK_OVERRIDE" -C "$WORK/kernel"
	KVER="$(ls "$WORK/kernel/usr/lib/modules" | head -n 1)"
else
	KDIR="${KERNEL_DIR_OVERRIDE:-$REPO_ROOT/build/local-kernel}"
	if [ ! -f "$KDIR/boot/vmlinuz" ] && [ ! -f "$KDIR/arch/arm/boot/zImage" ]; then
		echo "No staged kernel at $KDIR — compiling from source (kernel/linux)..."
		"$REPO_ROOT/scripts/build-kernel.sh" "$REPO_ROOT/kernel/linux" "$KDIR"
	fi
	echo "Using source-built kernel directory: $KDIR"
	if [ -f "$KDIR/boot/vmlinuz" ]; then
		VMLINUZ="$KDIR/boot/vmlinuz"
	else
		VMLINUZ="$KDIR/arch/arm/boot/zImage"
	fi
	if [ -d "$KDIR/usr/lib/modules" ]; then
		MOD_ROOT="$KDIR/usr/lib/modules"
	elif [ -d "$KDIR/lib/modules" ]; then
		MOD_ROOT="$KDIR/lib/modules"
	else
		echo "ERROR: Could not find modules directory in $KDIR" >&2
		exit 1
	fi
	KVER="$(ls "$MOD_ROOT" | head -n 1)"
	mkdir -p "$WORK/kernel/boot" "$WORK/kernel/usr/lib/modules"
	cp -f "$VMLINUZ" "$WORK/kernel/boot/vmlinuz"
	cp -a "$MOD_ROOT/$KVER" "$WORK/kernel/usr/lib/modules/"
fi
echo "Kernel version: $KVER"

# 4. Build zImage-dtb
ZIMAGE_DTB="$OUT_DIR/zImage-dtb-zb501kl"
cat "$WORK/kernel/boot/vmlinuz" "$OUT_DIR/qcom-msm8928-asus-zb501kl.dtb" > "$ZIMAGE_DTB"

# Helper to decompress a kernel module by basename into a flat directory
decompress_mod() {
	src_dir="$1"
	dst_dir="$2"
	name="$3"
	alt_hy="$(echo "$name" | tr '_' '-')"
	alt_us="$(echo "$name" | tr '-' '_')"
	found="$(find "$src_dir" \( -name "${name}.ko.zst" -o -name "${name}.ko" -o -name "${alt_hy}.ko.zst" -o -name "${alt_hy}.ko" -o -name "${alt_us}.ko.zst" -o -name "${alt_us}.ko" \) | head -n 1 || true)"
	if [ -z "$found" ]; then
		echo "WARN: module not found: $name"
		return 0
	fi
	base="$(basename "$found")"
	case "$base" in
		*.ko.zst) zstd -d -f -q "$found" -o "$dst_dir/${base%.zst}" ;;
		*.ko)     cp -f "$found" "$dst_dir/$base" ;;
	esac
}

# Helper to extract APK data members cleanly (fails on truncated/corrupt APK)
extract_apk() {
	apk_file="$1"
	dst="$2"
	python3 - "$apk_file" "$dst" <<'PY'
import sys, tarfile, zlib
apk_path, dst_dir = sys.argv[1], sys.argv[2]
raw = open(apk_path, "rb").read()
members = []
rem = raw
while rem:
    d = zlib.decompressobj(16 + zlib.MAX_WBITS)
    chunk = d.decompress(rem)
    if not d.eof:
        raise RuntimeError(f"Truncated gzip member in {apk_path}")
    members.append(chunk)
    rem = d.unused_data
# Data archive is the last gzip stream in signed/unsigned v2 APKs
import io
with tarfile.open(fileobj=io.BytesIO(members[-1]), mode="r:") as tf:
    to_extract = [
        m for m in tf.getmembers()
        if not m.name.startswith((".PKGINFO", ".SIGN.", ".pre-", ".post-", ".trigger"))
    ]
    tf.extractall(path=dst_dir, members=to_extract, filter="fully_trusted")
PY
}

# Helper to set root password using random-salted SHA-512 crypt (or ROOT_PW_HASH override)
set_default_root_pw() {
	shadow="$1/etc/shadow"
	[ -f "$shadow" ] || return 0
	if [ -n "${ROOT_PW_HASH:-}" ]; then
		HASH="$ROOT_PW_HASH"
	elif command -v openssl >/dev/null 2>&1; then
		HASH="$(openssl passwd -6 "${ROOT_PW:-pmos}")"
	else
		HASH="$(python3 -c 'import crypt, os; print(crypt.crypt(os.environ.get("ROOT_PW","pmos"), crypt.mksalt(crypt.METHOD_SHA512)))')" \
			|| { echo "ERROR: openssl (or python crypt) is required to generate root password hash!" >&2; exit 1; }
	fi
	python3 - "$shadow" "$HASH" <<'PY'
import sys
path, h = sys.argv[1], sys.argv[2]
if not h.startswith("$6$") and not h.startswith("$y$"):
    raise RuntimeError(f"Refusing invalid shadow hash format: {h[:10]}...")
lines = open(path, "r", encoding="utf-8").read().splitlines()
out = []
found = False
for line in lines:
    if line.startswith("root:"):
        parts = line.split(":")
        parts[1] = h
        out.append(":".join(parts))
        found = True
    else:
        out.append(line)
if not found:
    out.insert(0, f"root:{h}:0:0:99999:7:::")
open(path, "w", encoding="utf-8").write("\n".join(out) + "\n")
PY
	chmod 640 "$shadow"
}

# 5. Build unbrickable switch-root + rescue initramfs (using resolved manifest)
IR="$WORK/initramfs"
tar -xzf "$MINIROOTFS" -C "$IR"
while IFS= read -r apk; do
	[ -f "$apk" ] && extract_apk "$apk" "$IR"
done < "$INITRAMFS_APK_LIST"
mkdir -p "$IR/lib/modules/$KVER" "$IR/etc/dropbear"
for m in libcomposite u_ether usb_f_rndis u_serial usb_f_acm led-class-multicolor leds-qcom-lpg; do
	decompress_mod "$WORK/kernel/usr/lib/modules/$KVER" "$IR/lib/modules/$KVER" "$m"
done
cp -f "$REPO_ROOT/initramfs-overlay/init" "$IR/init"
chmod 755 "$IR/init"
set_default_root_pw "$IR"

INITRAMFS_OUT="$OUT_DIR/initramfs-zb501kl-${BUILD_PROFILE}.cpio.gz"
(cd "$IR" && find . -print0 | LC_ALL=C sort -z | cpio --null -o -R 0:0 --format=newc 2>/dev/null | gzip -n -9 > "$INITRAMFS_OUT")
echo "Built initramfs: $INITRAMFS_OUT ($(wc -c < "$INITRAMFS_OUT") bytes)"

# 6. Build Android boot image & verify it fits inside the 32 MiB boot partition
BOOT_OUT="$OUT_DIR/boot-zb501kl-${BUILD_PROFILE}.img"
python3 "$REPO_ROOT/scripts/mkbootimg.py" \
	--kernel "$ZIMAGE_DTB" \
	--ramdisk "$INITRAMFS_OUT" \
	--cmdline "$FULL_CMDLINE" \
	--base 0x00000000 \
	--kernel_offset 0x00008000 \
	--ramdisk_offset 0x02000000 \
	--second_offset 0x00f00000 \
	--tags_offset 0x00000100 \
	--pagesize 2048 \
	--output "$BOOT_OUT"

BOOT_SZ="$(wc -c < "$BOOT_OUT")"
if [ "$BOOT_SZ" -gt "$MAX_BOOT_BYTES" ]; then
	echo "ERROR: $BOOT_OUT ($BOOT_SZ B) exceeds 32 MiB boot partition limit!" >&2
	exit 1
fi

# 7. Build RootFS tarball
if [ "$BUILD_ROOTFS" = "1" ]; then
	RF="$WORK/rootfs"
	tar -xzf "$MINIROOTFS" -C "$RF"
	while IFS= read -r apk; do
		[ -f "$apk" ] && extract_apk "$apk" "$RF"
	done < "$APK_LIST"

	# Copy all kernel modules and run depmod for .ko.zst alias resolution
	mkdir -p "$RF/lib/modules" "$RF/usr/lib"
	cp -a "$WORK/kernel/usr/lib/modules/$KVER" "$RF/lib/modules/"
	if command -v depmod >/dev/null 2>&1; then
		depmod -b "$RF" "$KVER"
	else
		echo "ERROR: depmod is required to generate modules.dep!" >&2
		exit 1
	fi
	[ -s "$RF/lib/modules/$KVER/modules.dep" ] || { echo "ERROR: modules.dep is missing/empty after depmod!" >&2; exit 1; }

	# Decompress core modules used directly by /sbin/a007-init
	for m in $(grep -v '^[[:space:]]*#' "$REPO_ROOT/pmos_device/modules-initfs" | grep -v '^[[:space:]]*$'); do
		decompress_mod "$RF/lib/modules/$KVER" "$RF/lib/modules/$KVER" "$m"
	done

	# Apply rootfs overlay: install apk-unowned /sbin/a007-init AND copy to /sbin/init as fallback
	cp -a --remove-destination "$REPO_ROOT/rootfs-overlay/." "$RF/"
	rm -f "$RF/sbin/init"
	cp -f "$RF/sbin/a007-init" "$RF/sbin/init"
	chmod 755 "$RF/sbin/a007-init" "$RF/sbin/init" "$RF/usr/local/bin/a007-status" "$RF/usr/local/bin/wifi-connect"
	chmod 644 "$RF/etc/fstab" "$RF/etc/a007.conf" "$RF/etc/apk/repositories"

	# Build profile env inside image
	cat > "$RF/etc/a007-build.env" <<EOF
BUILD_PROFILE=$BUILD_PROFILE
DEBUG_MODE=$DEBUG_MODE
KERNEL_VERSION=$KVER
EOF

	# Include debug dumper ONLY on dev builds
	mkdir -p "$RF/usr/bin"
	if [ "$DEBUG_MODE" = "1" ]; then
		chmod 755 "$RF/usr/local/bin/a007-debug-dump"
		ln -sf /usr/local/bin/a007-debug-dump "$RF/usr/bin/a007-debug-dump"
	else
		rm -f "$RF/usr/local/bin/a007-debug-dump" "$RF/usr/bin/a007-debug-dump"
	fi

	ln -sf /usr/local/bin/a007-status "$RF/usr/bin/a007-status"
	ln -sf /usr/local/bin/wifi-connect "$RF/usr/bin/wifi-connect"

	if ! grep -q '^dhcpcd:' "$RF/etc/passwd"; then
		echo "dhcpcd:x:102:65533::/home/dhcpcd:/sbin/nologin" >> "$RF/etc/passwd"
	fi
	mkdir -p "$RF/home/dhcpcd" "$RF/var/db/dhcpcd" "$RF/var/lib/misc" "$RF/etc/dropbear" "$RF/etc/local.d"
	chmod 755 "$RF/home/dhcpcd"
	set_default_root_pw "$RF"

	ROOTFS_OUT="$OUT_DIR/zb501kl-rootfs-${BUILD_PROFILE}.tar.gz"
	tar --numeric-owner --owner=0 --group=0 -czf "$ROOTFS_OUT" -C "$RF" .
	echo "Built rootfs: $ROOTFS_OUT ($(wc -c < "$ROOTFS_OUT") bytes)"

	# 7b. Build Smart TWRP Flashable ZIP
	"$REPO_ROOT/scripts/build-twrp-zip.sh" "$BUILD_PROFILE" "$OUT_DIR" "$KVER" "$DEBUG_MODE"
fi

# 8. Checksums
CHECKSUM_FILES="qcom-msm8928-asus-zb501kl.dtb boot-zb501kl-${BUILD_PROFILE}.img initramfs-zb501kl-${BUILD_PROFILE}.cpio.gz"
[ -f "$OUT_DIR/zb501kl-rootfs-${BUILD_PROFILE}.tar.gz" ] && CHECKSUM_FILES="$CHECKSUM_FILES zb501kl-rootfs-${BUILD_PROFILE}.tar.gz"
[ -f "$OUT_DIR/zb501kl-pmos-${BUILD_PROFILE}.zip" ] && CHECKSUM_FILES="$CHECKSUM_FILES zb501kl-pmos-${BUILD_PROFILE}.zip"
(cd "$OUT_DIR" && sha256sum $CHECKSUM_FILES > SHA256SUMS.txt)
cat "$OUT_DIR/SHA256SUMS.txt"
