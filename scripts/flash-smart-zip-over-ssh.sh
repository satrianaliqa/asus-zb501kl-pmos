#!/bin/sh
# Unattended Smart TWRP Flashable ZIP installer over SSH (NO fastboot needed!)
# Uploads zip to /cache (mmcblk0p38), writes OpenRecoveryScript, writes
# boot-recovery BCB to misc (mmcblk0p19), and reboots into TWRP.
#
# Usage: scripts/flash-smart-zip-over-ssh.sh <target-host> <path-to-zb501kl-pmos.zip>
set -eu

HOST="${1:-}"
ZIP="${2:-}"

if [ -z "$HOST" ] || [ -z "$ZIP" ] || [ ! -f "$ZIP" ]; then
	echo "Usage: $0 <ssh-host> <path-to-zb501kl-pmos.zip>" >&2
	exit 1
fi

ZIP_NAME="$(basename "$ZIP")"
case "$ZIP_NAME" in
	*[!A-Za-z0-9._-]*|"")
		echo "ERROR: Unsafe ZIP filename '$ZIP_NAME' (use only A-Za-z0-9._-)." >&2
		exit 1
		;;
esac

LOCAL_SHA="$(sha256sum "$ZIP" | awk '{print $1}')"
ZIP_KB="$(awk -v b="$(wc -c < "$ZIP")" 'BEGIN { print int((b + 1023) / 1024) }')"
REQ_KB=$(( ZIP_KB * 2 + 24576 ))

echo "=== Smart TWRP ZIP Flash over SSH ==="
echo "Host: $HOST"
echo "ZIP : $ZIP_NAME (${ZIP_KB} KB, need ${REQ_KB} KB free on /cache, sha256=$LOCAL_SHA)"

# 1. Verify target identity & partition PARTNAMEs BEFORE touching anything
ssh -o BatchMode=yes -o ConnectTimeout=5 "$HOST" "
set -e
grep -q 'asus,zb501kl' /proc/device-tree/compatible || { echo 'ERROR: remote device is not asus,zb501kl!' >&2; exit 1; }
test -b /dev/mmcblk0p38
test -b /dev/mmcblk0p19
grep -q '^PARTNAME=cache$' /sys/block/mmcblk0/mmcblk0p38/uevent || { echo 'ERROR: mmcblk0p38 is not cache!' >&2; exit 1; }
grep -q '^PARTNAME=misc$'  /sys/block/mmcblk0/mmcblk0p19/uevent || { echo 'ERROR: mmcblk0p19 is not misc!' >&2; exit 1; }
mkdir -p /mnt/cache
mountpoint -q /mnt/cache || mount -t ext4 -o rw /dev/mmcblk0p38 /mnt/cache
mkdir -p /mnt/cache/recovery
FREE_KB=\$(df -Pk /mnt/cache | awk 'NR==2{print \$4}')
echo \"Cache free: \${FREE_KB} KB (required: ${REQ_KB} KB)\"
test \"\${FREE_KB:-0}\" -gt \"$REQ_KB\"
"

# 2. Stream ZIP to /cache and verify SHA-256
echo "Uploading $ZIP_NAME to /mnt/cache/$ZIP_NAME ..."
cat "$ZIP" | ssh -o BatchMode=yes "$HOST" "cat > '/mnt/cache/$ZIP_NAME' && sync && ACTUAL=\$(sha256sum '/mnt/cache/$ZIP_NAME' | awk '{print \$1}') && echo \"Remote SHA256: \$ACTUAL\" && test \"\$ACTUAL\" = \"$LOCAL_SHA\""

# 3. Write OpenRecoveryScript + OTA guard marker + boot-recovery BCB (misc) and reboot into TWRP
echo "Writing OpenRecoveryScript + BCB (boot-recovery)..."
ssh -o BatchMode=yes "$HOST" "
set -e
touch /run/ota-reboot-recovery
cat > /mnt/cache/recovery/openrecoveryscript <<'EOF'
install /cache/$ZIP_NAME
cmd rm -f /cache/$ZIP_NAME
cmd sync
cmd sleep 3
reboot system
EOF
chmod 644 /mnt/cache/recovery/openrecoveryscript
sync
umount /mnt/cache

# Write standard Android Bootloader Control Block (BCB): command='boot-recovery'
python3 -c '
data = b\"boot-recovery\" + b\"\\x00\" * (2048 - 13)
open(\"/run/bcb.bin\", \"wb\").write(data)
' 2>/dev/null || {
	dd if=/dev/zero of=/run/bcb.bin bs=2048 count=1 2>/dev/null
	printf 'boot-recovery' | dd of=/run/bcb.bin bs=1 conv=notrunc 2>/dev/null
}
dd if=/run/bcb.bin of=/dev/mmcblk0p19 bs=2048 count=1 conv=fsync 2>/dev/null
rm -f /run/bcb.bin
sync
echo 'Rebooting into TWRP for unattended Smart ZIP flash...'
reboot
"

echo "Done! TWRP will flash $ZIP_NAME, remove it from /cache, sync, sleep 3s, and reboot back into system."
echo "After boot, inspect /cache/pmos-flash.log to review the full installer report."
