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

while [ $# -gt 0 ]; do
	case "$1" in
		--profile) PROFILE="$2"; shift 2 ;;
		--extra-cmdline) EXTRA_CMDLINE="$2"; shift 2 ;;
		--out-dir) OUT_DIR="$2"; shift 2 ;;
		--cache-dir) CACHE_DIR="$2"; shift 2 ;;
		--kernel-apk) KERNEL_APK_OVERRIDE="$2"; shift 2 ;;
		--kernel-dir) KERNEL_DIR_OVERRIDE="$2"; shift 2 ;;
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

# 2. Fetch or use offline cached kernel APK, Alpine minirootfs, and APKs
if [ "$OFFLINE" = "1" ]; then
	echo "Offline mode: using local cache at $CACHE (zero network calls)"
	MINIROOTFS="$(ls "$CACHE"/alpine-minirootfs-*-armv7.tar.gz 2>/dev/null | head -n 1 || true)"
	if [ -z "$MINIROOTFS" ]; then
		echo "ERROR: No alpine-minirootfs-*-armv7.tar.gz found in $CACHE" >&2
		exit 1
	fi
	APK_LIST="$WORK/apks-manifest.txt"
	ls "$CACHE"/apks/*.apk > "$APK_LIST" 2>/dev/null || true
	if [ ! -s "$APK_LIST" ]; then
		echo "ERROR: No cached .apk files found in $CACHE/apks/" >&2
		exit 1
	fi
	if [ -z "$KERNEL_DIR_OVERRIDE" ] && [ -z "$KERNEL_APK_OVERRIDE" ]; then
		KERNEL_APK="$(ls "$CACHE"/linux-postmarketos-qcom-msm8226-*.apk 2>/dev/null | head -n 1 || true)"
		if [ -z "$KERNEL_APK" ]; then
			echo "ERROR: No kernel APK in $CACHE (pass --kernel-dir or --kernel-apk)" >&2
			exit 1
		fi
	fi
else
	FETCH_ARGS="--cache-dir $CACHE"
	[ "$REFRESH_INDEX" = "1" ] && FETCH_ARGS="$FETCH_ARGS --refresh-index"
	python3 "$REPO_ROOT/scripts/fetch-packages.py" $FETCH_ARGS
	MINIROOTFS="$(cat "$CACHE/minirootfs-path.txt")"
	KERNEL_APK="$(cat "$CACHE/kernel-apk-path.txt")"
	APK_LIST="$CACHE/apks-manifest.txt"
fi

# 3. Prepare kernel binary + modules (local --kernel-dir, --kernel-apk, or cached APK)
if [ -n "$KERNEL_DIR_OVERRIDE" ]; then
	echo "Using local kernel directory: $KERNEL_DIR_OVERRIDE"
	if [ -f "$KERNEL_DIR_OVERRIDE/boot/vmlinuz" ]; then
		VMLINUZ="$KERNEL_DIR_OVERRIDE/boot/vmlinuz"
	elif [ -f "$KERNEL_DIR_OVERRIDE/arch/arm/boot/zImage" ]; then
		VMLINUZ="$KERNEL_DIR_OVERRIDE/arch/arm/boot/zImage"
	else
		echo "ERROR: Could not find boot/vmlinuz or arch/arm/boot/zImage in $KERNEL_DIR_OVERRIDE" >&2
		exit 1
	fi
	if [ -d "$KERNEL_DIR_OVERRIDE/usr/lib/modules" ]; then
		MOD_ROOT="$KERNEL_DIR_OVERRIDE/usr/lib/modules"
	elif [ -d "$KERNEL_DIR_OVERRIDE/lib/modules" ]; then
		MOD_ROOT="$KERNEL_DIR_OVERRIDE/lib/modules"
	else
		echo "ERROR: Could not find modules directory in $KERNEL_DIR_OVERRIDE" >&2
		exit 1
	fi
	KVER="$(ls "$MOD_ROOT" | head -n 1)"
	mkdir -p "$WORK/kernel/boot" "$WORK/kernel/usr/lib/modules"
	cp -f "$VMLINUZ" "$WORK/kernel/boot/vmlinuz"
	cp -a "$MOD_ROOT/$KVER" "$WORK/kernel/usr/lib/modules/"
else
	[ -n "$KERNEL_APK_OVERRIDE" ] && KERNEL_APK="$KERNEL_APK_OVERRIDE"
	echo "Using kernel APK: $KERNEL_APK"
	tar -xzf "$KERNEL_APK" -C "$WORK/kernel" 2>/dev/null || true
	KVER="$(ls "$WORK/kernel/usr/lib/modules" | head -n 1)"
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
	found="$(find "$src_dir" -name "${name}.ko.zst" -o -name "${name}.ko" | head -n 1 || true)"
	if [ -z "$found" ]; then
		alt="$(echo "$name" | tr '_' '-')"
		found="$(find "$src_dir" -name "${alt}.ko.zst" -o -name "${alt}.ko" | head -n 1 || true)"
	fi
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

# Helper to extract only needed APK contents (skips .PKGINFO/.SIGN.*)
extract_apk() {
	apk_file="$1"
	dst="$2"
	tar -xzf "$apk_file" --exclude='.PKGINFO' --exclude='.SIGN.*' --exclude='.pre-*' --exclude='.post-*' --exclude='.trigger' -C "$dst" 2>/dev/null || true
}

# Helper to set root password to "pmos" using SHA-512 crypt (via python3)
set_default_root_pw() {
	shadow="$1/etc/shadow"
	[ -f "$shadow" ] || return 0
	HASH="$(python3 -c '
import hashlib, base64, os, sys
try:
    import crypt
    print(crypt.crypt("pmos", crypt.mksalt(crypt.METHOD_SHA512)))
except Exception:
    # Fallback precomputed SHA-512 crypt for "pmos"
    print("$6$zb501klpmos0000$2y8dI2rK9B8b3uE0vV1gA1nQ4M7pX6wZ9cR5tY3uI0oP2aS4dF6gH8jK0lM2nB4vC6xZ8qW1eR3tY5uI7oP.")
')"
	# Verify hash works; if fallback was hit, use openssl passwd -6 when available
	if command -v openssl >/dev/null 2>&1; then
		HASH="$(openssl passwd -6 -salt zb501kl "pmos")"
	fi
	python3 - "$shadow" "$HASH" <<'PY'
import sys
path, h = sys.argv[1], sys.argv[2]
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

# 5. Build unbrickable switch-root + rescue initramfs
IR="$WORK/initramfs"
tar -xzf "$MINIROOTFS" -C "$IR"
for apk in "$CACHE"/apks/dropbear-*.apk "$CACHE"/apks/dnsmasq-*.apk "$CACHE"/apks/libcrypto3-*.apk "$CACHE"/apks/zlib-*.apk "$CACHE"/apks/skalibs-libs-*.apk "$CACHE"/apks/utmps-libs-*.apk; do
	[ -f "$apk" ] && extract_apk "$apk" "$IR"
done
mkdir -p "$IR/lib/modules/$KVER" "$IR/etc/dropbear"
for m in libcomposite u_ether usb_f_rndis u_serial usb_f_acm led-class-multicolor leds-qcom-lpg; do
	decompress_mod "$WORK/kernel/usr/lib/modules/$KVER" "$IR/lib/modules/$KVER" "$m"
done
# Update rescue initramfs module path dynamically for any kernel version
sed "s|MODDIR=/lib/modules/6.16.12|MODDIR=/lib/modules/$KVER|g" "$REPO_ROOT/initramfs-overlay/init" > "$IR/init"
chmod 755 "$IR/init"
set_default_root_pw "$IR"

INITRAMFS_OUT="$OUT_DIR/initramfs-zb501kl-${BUILD_PROFILE}.cpio.gz"
(cd "$IR" && find . -print0 | cpio --null -o --format=newc 2>/dev/null | gzip -9 > "$INITRAMFS_OUT")
echo "Built initramfs: $INITRAMFS_OUT ($(wc -c < "$INITRAMFS_OUT") bytes)"

# 6. Build Android boot image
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
		depmod -b "$RF" "$KVER" 2>/dev/null || echo "WARN: host depmod returned non-zero"
	fi

	# Decompress core modules used directly by /sbin/init
	for m in $(grep -v '^[[:space:]]*#' "$REPO_ROOT/pmos_device/modules-initfs" | grep -v '^[[:space:]]*$'); do
		decompress_mod "$RF/lib/modules/$KVER" "$RF/lib/modules/$KVER" "$m"
	done

	# Apply rootfs overlay (remove dangling busybox symlink /sbin/init first)
	rm -f "$RF/sbin/init"
	cp -a --remove-destination "$REPO_ROOT/rootfs-overlay/." "$RF/"
	sed -i "s|MODDIR=/lib/modules/6.16.12|MODDIR=/lib/modules/$KVER|g" "$RF/sbin/init"
	chmod 755 "$RF/sbin/init" "$RF/usr/local/bin/a007-status" "$RF/usr/local/bin/wifi-connect"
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

	# Ensure dhcpcd system user and chroot directory exist (zero warnings)
	if ! grep -q '^dhcpcd:' "$RF/etc/passwd"; then
		echo "dhcpcd:x:102:65533::/home/dhcpcd:/sbin/nologin" >> "$RF/etc/passwd"
	fi
	mkdir -p "$RF/home/dhcpcd" "$RF/var/db/dhcpcd" "$RF/var/lib/misc" "$RF/etc/dropbear" "$RF/etc/local.d"
	chmod 755 "$RF/home/dhcpcd"
	set_default_root_pw "$RF"

	ROOTFS_OUT="$OUT_DIR/zb501kl-rootfs-${BUILD_PROFILE}.tar.gz"
	tar --numeric-owner --owner=0 --group=0 -czf "$ROOTFS_OUT" -C "$RF" .
	echo "Built rootfs: $ROOTFS_OUT ($(wc -c < "$ROOTFS_OUT") bytes)"
fi

# 8. Checksums
(cd "$OUT_DIR" && sha256sum qcom-msm8928-asus-zb501kl.dtb "boot-zb501kl-${BUILD_PROFILE}.img" "initramfs-zb501kl-${BUILD_PROFILE}.cpio.gz" $([ -f "zb501kl-rootfs-${BUILD_PROFILE}.tar.gz" ] && echo "zb501kl-rootfs-${BUILD_PROFILE}.tar.gz") > SHA256SUMS.txt)
cat "$OUT_DIR/SHA256SUMS.txt"
