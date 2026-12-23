#!/bin/sh
# Unattended Smart TWRP Flashable ZIP installer over SSH (NO fastboot needed!)
# Uploads zip to /cache (mmcblk0p38), writes OpenRecoveryScript, writes
# boot-recovery BCB to misc (mmcblk0p19), and reboots into TWRP.
#
# Usage: scripts/flash-smart-zip-over-ssh.sh <target-host> <path-to-zb501kl-pmos.zip>
set -eu

HOST="${1:-root@192.168.11.115}"
ZIP="${2:-}"

if [ -z "$ZIP" ] || [ ! -f "$ZIP" ]; then
	echo "Usage: $0 <user@host> <path-to-zb501kl-pmos.zip>" >&2
	exit 1
fi

ZIP_NAME="$(basename "$ZIP")"
LOCAL_SHA="$(sha256sum "$ZIP" | awk '{print $1}')"
echo "=== Smart TWRP ZIP Flash over SSH ==="
echo "Host: $HOST"
echo "ZIP : $ZIP_NAME (sha256=$LOCAL_SHA)"

# 1. Verify SSH & locate cache (p38) + misc (p19)
ssh -o BatchMode=yes -o ConnectTimeout=5 "$HOST" '
set -e
test -b /dev/mmcblk0p38
test -b /dev/mmcblk0p19
mkdir -p /mnt/cache
mountpoint -q /mnt/cache || mount -t ext4 -o rw /dev/mmcblk0p38 /mnt/cache
mkdir -p /mnt/cache/recovery
FREE_KB=$(df -k /mnt/cache | awk "NR==2{print \$4}")
echo "Cache free: ${FREE_KB} KB"
test "${FREE_KB:-0}" -gt 40000
'

# 2. Stream ZIP to /cache and verify SHA-256
echo "Uploading $ZIP_NAME to /mnt/cache/$ZIP_NAME ..."
cat "$ZIP" | ssh -o BatchMode=yes "$HOST" "cat > /mnt/cache/$ZIP_NAME && sync && ACTUAL=\$(sha256sum /mnt/cache/$ZIP_NAME | awk '{print \$1}') && echo \"Remote SHA256: \$ACTUAL\" && test \"\$ACTUAL\" = \"$LOCAL_SHA\""

# 3. Write OpenRecoveryScript + boot-recovery BCB (misc) and reboot into TWRP
echo "Writing OpenRecoveryScript + BCB (boot-recovery)..."
ssh -o BatchMode=yes "$HOST" "
set -e
cat > /mnt/cache/recovery/openrecoveryscript <<'EOF'
install /cache/$ZIP_NAME
cmd sync
cmd sleep 3
reboot system
EOF
chmod 644 /mnt/cache/recovery/openrecoveryscript
sync
umount /mnt/cache

# Write standard Android Bootloader Control Block (BCB): command='boot-recovery'
printf 'boot-recovery' | dd of=/run/bcb.bin bs=1 count=13 conv=notrunc 2>/dev/null || true
python3 -c '
data = b\"boot-recovery\" + b\"\\x00\" * (2048 - 13)
open(\"/run/bcb.bin\", \"wb\").write(data)
' 2>/dev/null || (dd if=/dev/zero of=/run/bcb.bin bs=2048 count=1 2>/dev/null && printf 'boot-recovery' | dd of=/run/bcb.bin bs=1 conv=notrunc 2>/dev/null)
dd if=/run/bcb.bin of=/dev/mmcblk0p19 bs=2048 count=1 conv=fsync 2>/dev/null
rm -f /run/bcb.bin
sync
echo 'Rebooting into TWRP for unattended Smart ZIP flash...'
reboot
"

echo "Done! TWRP will flash $ZIP_NAME, sync, sleep 3s, and reboot back into system."
echo "After boot, inspect /cache/pmos-flash.log to review the full installer report."
