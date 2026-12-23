#!/bin/sh
# Helper: Flash zb501kl-pmos-<profile>.zip unattended via TWRP OpenRecoveryScript
# Usage: scripts/flash-via-twrp.sh <path-to-zip> [--fresh-wipe]
set -eu

ZIP="${1:-}"
MODE_FLAG="${2:-}"

if [ -z "$ZIP" ] || [ ! -f "$ZIP" ]; then
	echo "Usage: $0 <path-to-zb501kl-pmos.zip> [--fresh-wipe]" >&2
	exit 1
fi

ZIP_NAME="$(basename "$ZIP")"
REMOTE_ZIP="/sdcard/$ZIP_NAME"

echo "Checking ADB device (must be in TWRP recovery)..."
adb get-state >/dev/null 2>&1 || { echo "ERROR: No ADB device detected." >&2; exit 1; }

echo "Pushing $ZIP -> $REMOTE_ZIP ..."
adb push "$ZIP" "$REMOTE_ZIP"

ORS="install $REMOTE_ZIP
cmd sync
cmd sleep 3
reboot system"

if [ "$MODE_FLAG" = "--fresh-wipe" ]; then
	ORS="cmd touch /cache/pmos_allow_wipe
$ORS"
fi

echo "Writing /cache/recovery/openrecoveryscript ..."
adb shell "mkdir -p /cache/recovery && printf '%s\n' '$ORS' > /cache/recovery/openrecoveryscript"

echo "Rebooting into recovery to execute OpenRecoveryScript..."
adb reboot recovery
echo "Done! TWRP will flash $ZIP_NAME, sync, sleep 3s, and reboot to system."
