#!/bin/sh
# Helper: Flash zb501kl-pmos-<profile>.zip unattended via TWRP OpenRecoveryScript
# Pushes to /cache (NOT /sdcard, which may be userdata bind-mount or volatile RAM).
# Usage: scripts/flash-via-twrp.sh <path-to-zip> [--fresh-wipe]
set -eu

ZIP="${1:-}"
MODE_FLAG="${2:-}"

if [ -z "$ZIP" ] || [ ! -f "$ZIP" ]; then
	echo "Usage: $0 <path-to-zb501kl-pmos.zip> [--fresh-wipe]" >&2
	exit 1
fi
if [ -n "$MODE_FLAG" ] && [ "$MODE_FLAG" != "--fresh-wipe" ]; then
	echo "ERROR: Unknown option '$MODE_FLAG' (supported: --fresh-wipe)" >&2
	exit 1
fi

ZIP_NAME="$(basename "$ZIP")"
case "$ZIP_NAME" in
	*[!A-Za-z0-9._-]*|"")
		echo "ERROR: Unsafe ZIP filename '$ZIP_NAME' (use only A-Za-z0-9._-)." >&2
		exit 1
		;;
esac

REMOTE_ZIP="/cache/$ZIP_NAME"
LOCAL_SHA="$(sha256sum "$ZIP" | awk '{print $1}')"

echo "Checking ADB device (must be in TWRP recovery)..."
STATE="$(adb get-state 2>/dev/null || true)"
if [ "$STATE" != "recovery" ]; then
	echo "ERROR: ADB state is '${STATE:-none}' (expected 'recovery'). Boot into TWRP first!" >&2
	exit 1
fi

echo "Checking /cache free space..."
ZIP_KB="$(awk -v b="$(wc -c < "$ZIP")" 'BEGIN { print int((b + 1023) / 1024) }')"
REQ_KB=$(( ZIP_KB * 2 + 24576 ))
FREE_KB="$(adb shell "df -Pk /cache | awk 'NR==2{print \$4}'" | tr -d '\r\n ')"
if [ "${FREE_KB:-0}" -lt "$REQ_KB" ] 2>/dev/null; then
	echo "ERROR: Insufficient /cache space (${FREE_KB:-0} KB free, need ${REQ_KB} KB)." >&2
	exit 1
fi

echo "Pushing $ZIP -> $REMOTE_ZIP ..."
adb push "$ZIP" "$REMOTE_ZIP"
REMOTE_SHA="$(adb shell "sha256sum '$REMOTE_ZIP' 2>/dev/null | awk '{print \$1}'" | tr -d '\r\n ')"
if [ "$REMOTE_SHA" != "$LOCAL_SHA" ]; then
	echo "ERROR: SHA-256 mismatch after push ($REMOTE_SHA != $LOCAL_SHA)!" >&2
	adb shell "rm -f '$REMOTE_ZIP'" || true
	exit 1
fi

ORS="install $REMOTE_ZIP
cmd rm -f $REMOTE_ZIP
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
echo "Done! TWRP will flash $ZIP_NAME, remove it from /cache, sync, sleep 3s, and reboot to system."
