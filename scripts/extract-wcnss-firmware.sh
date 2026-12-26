#!/bin/sh
# Helper for users to extract signed WCNSS firmware from their own Android 6 /system dump
# Do NOT commit extracted proprietary files to public git repositories.
set -eu

if [ $# -lt 2 ]; then
	echo "Usage: $0 <path-to-android-system-etc-firmware> <output-dir>"
	echo "Example: $0 /mnt/android_system/etc/firmware ./extracted_wcnss"
	exit 1
fi

SRC="$1"
DST="$2"
FILES="wcnss.mdt wcnss.b00 wcnss.b01 wcnss.b02 wcnss.b04 wcnss.b06 wcnss.b07 wcnss.b08 wcnss.b09"

for f in $FILES; do
	if [ ! -f "$SRC/$f" ]; then
		echo "ERROR: missing $SRC/$f (ensure you use /system/etc/firmware, NOT /firmware/image)" >&2
		exit 1
	fi
done

B01_SZ="$(wc -c < "$SRC/wcnss.b01" | tr -d ' \t\r\n')"
if [ "$B01_SZ" -lt 4000 ]; then
	echo "WARNING: wcnss.b01 is only $B01_SZ bytes — this looks like UNSIGNED firmware!" >&2
	echo "TrustZone will reject it with error -5 (-EIO). Pull from /system/etc/firmware/." >&2
	exit 1
fi

mkdir -p "$DST"
for f in $FILES; do
	cp -f "$SRC/$f" "$DST/$f"
done

sha256sum "$DST"/wcnss.*
echo "OK: Copy $DST/wcnss.* into /lib/firmware/qcom/msm8926/zb501kl/ on the device rootfs."
