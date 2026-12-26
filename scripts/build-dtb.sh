#!/bin/sh
set -eu

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="${1:-$REPO_ROOT/out}"
mkdir -p "$OUT_DIR"

DTS="$REPO_ROOT/dts/qcom-msm8928-asus-zb501kl.dts"
DTB="$OUT_DIR/qcom-msm8928-asus-zb501kl.dtb"
TMP_PP="$(mktemp "$OUT_DIR/.zb501kl.dts.pp.XXXXXX")"
trap 'rm -f "$TMP_PP"' EXIT

cpp -nostdinc \
	-I "$REPO_ROOT/dts/include" \
	-I "$REPO_ROOT/dts/ref" \
	-undef -x assembler-with-cpp \
	"$DTS" > "$TMP_PP"

dtc -I dts -O dtb -o "$DTB" "$TMP_PP"
rm -f "$TMP_PP"
trap - EXIT
echo "Built DTB: $DTB ($(wc -c < "$DTB") bytes)"
